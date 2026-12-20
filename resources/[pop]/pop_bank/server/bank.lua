-- Sessions, état envoyé à la NUI, dépôt, retrait, virement, historique, entreprise,
-- carte, chéquier, coffres. Chaque callback suit l'ordre §4 (Bank.Register, server/common.lua).

local BANKS = {}
for _, b in ipairs(Config.Banks) do BANKS[b.id] = b end

-- Modèles ATM autorisés (hash non signé).
local function u32(h) return math.floor(tonumber(h) or 0) % 4294967296 end
local ATM_MODELS = {}
for _, m in ipairs(Config.Atm.Models) do ATM_MODELS[u32(joaat(m))] = true end

local function placeLabel(session)
    if session.kind == 'bank' then return BANKS[session.id] and BANKS[session.id].label or session.id end
    return L('atm_title')
end

------------------------------------------------------------------------
-- État (§4.2)
------------------------------------------------------------------------

function Bank.BuildState(src, identifier, session)
    local isBank = session.kind == 'bank'
    local history = Bank.GetHistory(identifier, 1, isBank and 10 or 5)

    local company
    if isBank then
        local boss, job = Bank.IsBoss(src)
        if boss then
            company = {
                label = job.label,
                account = Bank.GetAccountNumber('company_' .. job.name),
                balance = Bank.Company.Get(job.name) or -1,
            }
        end
    end

    local cheques
    if Config.Cheques.Enabled and Bank.ItemsWithMeta() then
        cheques = { enabled = Bank.ChequesEnabled(), price = Config.Cheques.Price, companyPrice = Config.Cheques.CompanyPrice }
    end

    return {
        kind = session.kind,
        label = placeLabel(session),
        name = Bridge.GetName(src) or '',
        account = Bank.GetAccountNumber(identifier) or '',
        balance = Bank.Accounts.Get(src) or 0,
        cash = Bank.CashAvailable() and Bridge.GetMoney(src, 'cash') or -1,
        history = history,
        company = company,
        card = {
            enabled = Config.Card.Enabled == true,
            has = Config.Card.Enabled == true and Bridge.HasItem(src, Config.Card.Item) or false,
            price = Config.Card.Price,
        },
        cheques = cheques,
        safe = Bank.SafeAvailable(),
        limits = {
            min = 1, max = Config.MaxAmount, atmMax = Config.Atm.MaxWithdraw,
            transferMin = Config.Transfer.Min, transferMax = Config.Transfer.Max,
        },
        quick = Config.Atm.QuickAmounts,
        currency = Config.Currency,
    }
end

local function ok(ctx)
    return true, Bank.BuildState(ctx.src, ctx.identifier, ctx.session)
end

local function amountArg(max)
    return function(amount)
        local n = Bank.ValidAmount(amount, max)
        if not n then return nil, 'invalid_amount' end
        return { amount = n }
    end
end

------------------------------------------------------------------------
-- Ouverture / fermeture
------------------------------------------------------------------------

local function finite(n) return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge end

Bank.Register('pop_bank:open', {
    args = function(kind, id, atm)
        if kind == 'bank' then
            if type(id) ~= 'string' or not BANKS[id] then return nil, 'error' end
            return { kind = kind, bank = BANKS[id] }
        elseif kind == 'atm' then
            -- Le client peut envoyer (kind, nil, atm) ou (kind, atm).
            atm = type(atm) == 'table' and atm or id
            if type(atm) ~= 'table' or not finite(atm.x) or not finite(atm.y) or not finite(atm.z) then return nil, 'error' end
            if not ATM_MODELS[u32(atm.model)] then return nil, 'error' end
            return { kind = kind, coords = vector3(atm.x, atm.y, atm.z) }
        end
        return nil, 'error'
    end,
}, function(ctx, a)
    local src = ctx.src
    if Bridge.IsDead(src) then return false, 'error' end
    if a.kind == 'bank' then
        if not Bridge.IsNear(src, a.bank.coords, Config.UseDistance) then return false, 'too_far' end
        Bank.Sessions[src] = { kind = 'bank', id = a.bank.id, coords = a.bank.coords, at = os.time() }
    else
        if not Bridge.IsNear(src, a.coords, Config.Atm.Distance) then return false, 'too_far' end
        if Config.Card.Enabled and not Bridge.HasItem(src, Config.Card.Item) then return false, 'card_none' end
        Bank.Sessions[src] = { kind = 'atm', coords = a.coords, at = os.time() }
    end
    ctx.session = Bank.Sessions[src]
    if not Bank.GetAccountNumber(ctx.identifier) then
        Bank.Sessions[src] = nil
        return false, 'error'
    end
    return ok(ctx)
end)

Bank.Register('pop_bank:close', { ready = false }, function(ctx)
    Bank.Sessions[ctx.src] = nil
    return true
end)

Bank.Register('pop_bank:state', { session = 'any' }, ok)

------------------------------------------------------------------------
-- Dépôt / retrait
------------------------------------------------------------------------

Bank.Register('pop_bank:deposit', { args = amountArg(), session = 'any', lock = true }, function(ctx, a)
    local src, n = ctx.src, a.amount
    if not Bank.CashAvailable() then return false, 'cash_unavailable' end
    if not Bridge.RemoveMoney(src, 'cash', n, 'pop_bank') then return false, 'not_enough_cash' end
    if not Bank.Accounts.Add(src, n, 'pop_bank') then
        Bridge.AddMoney(src, 'cash', n, 'pop_bank')
        return false, 'error'
    end
    Bank.AddHistory(ctx.identifier, 'deposit', n, nil, nil, Bank.Accounts.Get(src), src)
    Bank.Notify(src, L('deposit_ok', Bank.Money(n)), 'success')
    Bank.Log('log_deposit', { log_amount = Bank.Money(n), log_place = placeLabel(ctx.session) }, src)
    return ok(ctx)
end)

Bank.Register('pop_bank:withdraw', { args = amountArg(), session = 'any', lock = true }, function(ctx, a)
    local src, n = ctx.src, a.amount
    if ctx.session.kind == 'atm' and n > Config.Atm.MaxWithdraw then
        return false, 'amount_too_high', { Bank.Money(Config.Atm.MaxWithdraw) }
    end
    if not Bank.CashAvailable() then return false, 'cash_unavailable' end
    if not Bank.Accounts.Remove(src, n, 'pop_bank') then return false, 'not_enough_bank' end
    if not Bridge.AddMoney(src, 'cash', n, 'pop_bank') then
        Bank.Accounts.Add(src, n, 'pop_bank')
        return false, 'inventory_full'
    end
    Bank.AddHistory(ctx.identifier, 'withdraw', n, nil, nil, Bank.Accounts.Get(src), src)
    Bank.Notify(src, L('withdraw_ok', Bank.Money(n)), 'success')
    Bank.Log('log_withdraw', { log_amount = Bank.Money(n), log_place = placeLabel(ctx.session) }, src)
    return ok(ctx)
end)

------------------------------------------------------------------------
-- Virement (§10.4)
------------------------------------------------------------------------

-- Destinataire : { owner, src?, job?, display } ou nil.
local function resolveTarget(target)
    if target:match('^%d+$') then
        local tsrc = tonumber(target)
        local id = tsrc and Bridge.GetPlayer(tsrc) and Bridge.GetIdentifier(tsrc)
        if not id then return nil end
        return { owner = id, src = tsrc, display = Bridge.GetName(tsrc) or target }
    end
    local number = target:upper()
    if not number:match('^%u+%-%d+$') then return nil end
    local owner = Bank.FindByAccountNumber(number)
    if not owner then return nil end
    local job = owner:match('^company_(.+)$')
    if job then
        if not Bank.ValidJob(job) then return nil end
        return { owner = owner, job = job, display = Bank.GetJobs()[job] or number }
    end
    local tsrc = Bank.FindOnline(owner)
    return { owner = owner, src = tsrc, display = tsrc and Bridge.GetName(tsrc) or number }
end

local function credit(t, n, reason)
    if t.job then return Bank.Company.Add(t.job, n, reason) end
    if t.src and Bank.Mode ~= 'internal' then return Bank.Accounts.Add(t.src, n, reason) end
    return Bank.Accounts.AddOffline(t.owner, n)
end

Bank.Register('pop_bank:transfer', {
    args = function(target, amount, note)
        if type(target) ~= 'string' then return nil, 'target_not_found' end
        target = target:match('^%s*(.-)%s*$')
        if #target < 1 or #target > 20 then return nil, 'target_not_found' end
        local n = Bank.ValidAmount(amount, Config.Transfer.Max)
        if not n or n < Config.Transfer.Min then return nil, 'invalid_amount' end
        if note ~= nil and type(note) ~= 'string' then return nil, 'error' end
        return { target = target, amount = n, note = Bank.CleanText(note or '', 60) }
    end,
    session = 'bank', lock = true,
}, function(ctx, a)
    local src, n = ctx.src, a.amount
    local t = resolveTarget(a.target)
    if not t then return false, 'target_not_found' end
    if t.owner == ctx.identifier then return false, 'target_self' end
    local note = a.note ~= '' and a.note or nil
    local fromName = Bridge.GetName(src) or ''

    if not Bank.Accounts.Remove(src, n, 'pop_bank transfer') then return false, 'not_enough_bank' end
    if not credit(t, n, 'pop_bank transfer') then
        Bank.Accounts.Add(src, n, 'pop_bank refund')
        Bank.Error('transfer of %d failed, sender refunded', n)
        return false, 'transfer_failed'
    end

    Bank.AddHistory(ctx.identifier, 'transfer_out', n, t.display, note, Bank.Accounts.Get(src), src)
    Bank.AddHistory(t.owner, 'transfer_in', n, fromName, note, 0, t.src)
    Bank.Notify(src, L('transfer_ok', Bank.Money(n), t.display), 'success')
    if t.src and not t.job then TriggerClientEvent('pop_bank:client:received', t.src, n, fromName) end
    Bank.Log('log_transfer', {
        log_amount = Bank.Money(n), log_target = t.display, log_note = note, log_place = placeLabel(ctx.session),
    }, src)
    return ok(ctx)
end)

------------------------------------------------------------------------
-- Historique
------------------------------------------------------------------------

Bank.Register('pop_bank:history', {
    args = function(scope, page)
        if scope ~= 'personal' and scope ~= 'company' then return nil, 'error' end
        page = tonumber(page)
        if not page or page ~= math.floor(page) or page < 1 or page > 50 then return nil, 'error' end
        page = math.floor(page)
        return { scope = scope, page = page }
    end,
    session = 'any',
}, function(ctx, a)
    local owner = ctx.identifier
    if a.scope == 'company' then
        if ctx.session.kind ~= 'bank' then return false, 'not_at_bank' end
        local boss, job = Bank.IsBoss(ctx.src)
        if not boss then return false, 'company_boss_only' end
        owner = 'company_' .. job.name
    end
    local items, more = Bank.GetHistory(owner, a.page, 10)
    return true, { items = items, page = a.page, more = more }
end)

------------------------------------------------------------------------
-- Compte d'entreprise (patron revérifié à chaque opération)
------------------------------------------------------------------------

Bank.Register('pop_bank:companyDeposit', { args = amountArg(), session = 'bank', lock = true }, function(ctx, a)
    local src, n = ctx.src, a.amount
    local boss, job = Bank.IsBoss(src)
    if not boss then return false, 'company_boss_only' end
    if not Bank.Accounts.Remove(src, n, 'pop_bank company') then return false, 'not_enough_bank' end
    if not Bank.Company.Add(job.name, n, 'pop_bank') then
        Bank.Accounts.Add(src, n, 'pop_bank refund')
        return false, 'company_unavailable'
    end
    local name = Bridge.GetName(src) or ''
    Bank.AddHistory(ctx.identifier, 'transfer_out', n, job.label, nil, Bank.Accounts.Get(src), src)
    Bank.AddHistory('company_' .. job.name, 'deposit', n, name, nil, Bank.Company.Get(job.name) or 0, src)
    Bank.Notify(src, L('company_deposit_ok', Bank.Money(n)), 'success')
    Bank.Log('log_company', { log_amount = Bank.Money(n), log_target = job.label, log_note = L('company_deposit') }, src)
    return ok(ctx)
end)

Bank.Register('pop_bank:companyWithdraw', { args = amountArg(), session = 'bank', lock = true }, function(ctx, a)
    local src, n = ctx.src, a.amount
    local boss, job = Bank.IsBoss(src)
    if not boss then return false, 'company_boss_only' end
    if not Bank.Company.Remove(job.name, n, 'pop_bank') then return false, 'company_no_funds' end
    if not Bank.Accounts.Add(src, n, 'pop_bank company') then
        Bank.Company.Add(job.name, n, 'pop_bank refund')
        return false, 'error'
    end
    local name = Bridge.GetName(src) or ''
    Bank.AddHistory('company_' .. job.name, 'withdraw', n, name, nil, Bank.Company.Get(job.name) or 0, src)
    Bank.AddHistory(ctx.identifier, 'transfer_in', n, job.label, nil, Bank.Accounts.Get(src), src)
    Bank.Notify(src, L('company_withdraw_ok', Bank.Money(n)), 'success')
    Bank.Log('log_company', { log_amount = Bank.Money(n), log_target = job.label, log_note = L('company_withdraw') }, src)
    return ok(ctx)
end)

------------------------------------------------------------------------
-- Services : carte bancaire, chéquiers
------------------------------------------------------------------------

Bank.Register('pop_bank:orderCard', { session = 'bank', lock = true }, function(ctx)
    local src = ctx.src
    if not Config.Card.Enabled then return false, 'error' end
    local item, price = Config.Card.Item, math.floor(tonumber(Config.Card.Price) or 0)
    if Bridge.HasItem(src, item) then return false, 'card_already' end
    if not Bank.Items.CanCarry(src, item) then return false, 'inventory_full' end
    if price > 0 and not Bank.Accounts.Remove(src, price, 'pop_bank card') then return false, 'not_enough_bank' end
    local meta = { account = Bank.GetAccountNumber(ctx.identifier), holder = Bridge.GetName(src) }
    if not Bank.Items.Give(src, item, meta) then
        if price > 0 then Bank.Accounts.Add(src, price, 'pop_bank refund') end
        return false, 'inventory_full'
    end
    if price > 0 then
        Bank.AddHistory(ctx.identifier, 'purchase', price, nil, nil, Bank.Accounts.Get(src), src)
        Bank.Log('log_purchase', { log_amount = Bank.Money(price), log_note = item, log_place = placeLabel(ctx.session) }, src)
    end
    Bank.Notify(src, L('card_ok'), 'success')
    return ok(ctx)
end)

Bank.Register('pop_bank:orderCheckbook', {
    args = function(company) return { company = company == true } end,
    session = 'bank', lock = true,
}, function(ctx, a)
    local src = ctx.src
    if not Bank.ChequesEnabled() then return false, 'cheques_disabled' end
    local item = a.company and 'checkbook_company' or 'checkbook'
    if not Bank.Items.CanCarry(src, item) then return false, 'inventory_full' end

    if a.company then
        local boss, job = Bank.IsBoss(src)
        if not boss then return false, 'company_boss_only' end
        local price = math.floor(tonumber(Config.Cheques.CompanyPrice) or 0)
        if price > 0 and not Bank.Company.Remove(job.name, price, 'pop_bank checkbook') then return false, 'company_no_funds' end
        if not Bank.Items.Give(src, item, { company = job.name, companyLabel = job.label }) then
            if price > 0 then Bank.Company.Add(job.name, price, 'pop_bank refund') end
            return false, 'inventory_full'
        end
        if price > 0 then
            Bank.AddHistory('company_' .. job.name, 'purchase', price, Bridge.GetName(src), nil, Bank.Company.Get(job.name) or 0, src)
            Bank.Log('log_purchase', { log_amount = Bank.Money(price), log_target = job.label, log_note = item }, src)
        end
    else
        local price = math.floor(tonumber(Config.Cheques.Price) or 0)
        if price > 0 and not Bank.Accounts.Remove(src, price, 'pop_bank checkbook') then return false, 'not_enough_bank' end
        if not Bank.Items.Give(src, item, nil) then
            if price > 0 then Bank.Accounts.Add(src, price, 'pop_bank refund') end
            return false, 'inventory_full'
        end
        if price > 0 then
            Bank.AddHistory(ctx.identifier, 'purchase', price, nil, nil, Bank.Accounts.Get(src), src)
            Bank.Log('log_purchase', { log_amount = Bank.Money(price), log_note = item }, src)
        end
    end
    Bank.Notify(src, L('checkbook_ok'), 'success')
    return ok(ctx)
end)

------------------------------------------------------------------------
-- Coffres pop_inventory (id calculé ici, jamais par le client)
------------------------------------------------------------------------

Bank.Register('pop_bank:openSafe', {
    args = function(scope)
        if scope ~= 'personal' and scope ~= 'company' then return nil, 'error' end
        return { scope = scope }
    end,
    session = 'bank',
}, function(ctx, a)
    if not Bank.SafeAvailable() then return false, 'safe_unavailable' end
    local chestId, label
    if a.scope == 'personal' then
        chestId, label = 'bank_personal_' .. ctx.identifier, L('safe_personal')
    else
        local boss, job = Bank.IsBoss(ctx.src)
        if not boss then return false, 'company_boss_only' end
        chestId, label = 'bank_company_' .. job.name, L('safe_company', job.label)
    end
    TriggerClientEvent('pop_bank:client:openSafe', ctx.src, chestId, label, Config.Safe.Slots, Config.Safe.MaxWeight)
    return true
end)
