-- Chèques (logique v1 et checksystem gardée, table banking_checks inchangée).
-- Écriture : aucun débit, le chèque est un objet 'check' avec meta + une ligne 'active'.
-- Dépôt : réservation atomique, puis débit de l'émetteur, crédit du bénéficiaire, retrait de l'objet.

local function heldChecks(src)
    local out = {}
    for _, it in ipairs(Bank.Items.List(src, 'check')) do
        if it.meta.checkId ~= nil then out[#out + 1] = it end
    end
    return out
end

------------------------------------------------------------------------
-- Chèques portés
------------------------------------------------------------------------

Bank.Register('pop_bank:getChecks', { session = 'bank' }, function(ctx)
    local checks = {}
    for _, it in ipairs(heldChecks(ctx.src)) do
        local m = it.meta
        checks[#checks + 1] = {
            checkId = tostring(m.checkId),
            amount = math.floor(tonumber(m.montant) or 0),
            payee = tostring(m.beneficiaire or ''),
            companyLabel = m.issuerCompanyLabel,
            memo = tostring(m.motif or ''),
        }
    end
    return true, { checks = checks }
end)

------------------------------------------------------------------------
-- Dépôt (§10.6)
------------------------------------------------------------------------

local SQL_REVERT = "UPDATE banking_checks SET status = 'active', deposited_at = NULL WHERE unique_check_id = ?"

Bank.Register('pop_bank:depositCheque', {
    args = function(checkId)
        if type(checkId) == 'number' then checkId = tostring(math.floor(checkId)) end
        if type(checkId) ~= 'string' or #checkId < 1 or #checkId > 50 then return nil, 'check_not_found' end
        return { checkId = checkId }
    end,
    session = 'bank', lock = true,
}, function(ctx, a)
    local src, checkId = ctx.src, a.checkId
    local row = Bank.Sql.single('SELECT * FROM banking_checks WHERE unique_check_id = ?', { checkId })
    if not row then return false, 'check_not_found' end
    if row.status ~= 'active' then return false, 'check_already_used' end

    local held
    for _, it in ipairs(heldChecks(src)) do
        if tostring(it.meta.checkId) == checkId then
            held = it
            break
        end
    end
    if not held then return false, 'check_not_held' end

    local amount = math.floor(tonumber(row.amount) or 0)
    if amount <= 0 then return false, 'check_invalid' end

    -- Bénéficiaire : entreprise (label exact) → seul son patron, crédit sur le compte d'entreprise.
    local orderJob, orderLabel = Bank.FindJobByLabel(row.receiver_name)
    if orderJob then
        local boss, job = Bank.IsBoss(src)
        if not boss or job.name ~= orderJob then return false, 'check_boss_only', { orderLabel } end
    end

    -- Émetteur : entreprise du chéquier ou compte perso (en ligne ou non).
    local issuerJob = row.issuer_company
    if issuerJob ~= nil and not Bank.ValidJob(issuerJob) then return false, 'check_invalid' end
    local issuerOwner = issuerJob and ('company_' .. issuerJob) or row.issuer_identifier
    if issuerJob then
        local balance = Bank.Company.Get(issuerJob)
        if not balance or balance < amount then return false, 'issuer_no_funds' end
    else
        local online = Bank.Mode ~= 'internal' and Bank.FindOnline(row.issuer_identifier)
        if online and Bank.Accounts.Get(online) < amount then return false, 'issuer_no_funds' end
    end

    -- Réservation atomique : un autre dépôt du même chèque obtient affected = 0.
    local claimed = Bank.Sql.update(
        "UPDATE banking_checks SET status = 'deposited', deposited_at = NOW() WHERE unique_check_id = ? AND status = 'active'",
        { checkId })
    if claimed ~= 1 then return false, 'check_just_used' end

    local function revertClaim() Bank.Sql.update(SQL_REVERT, { checkId }) end

    -- 1. Débit de l'émetteur.
    local debited
    if issuerJob then
        debited = Bank.Company.Remove(issuerJob, amount, 'pop_bank cheque')
    else
        debited = Bank.Accounts.RemoveOwner(row.issuer_identifier, amount, 'pop_bank cheque')
    end
    if not debited then
        revertClaim()
        return false, 'issuer_no_funds'
    end
    local function refundIssuer()
        if issuerJob then return Bank.Company.Add(issuerJob, amount, 'pop_bank refund') end
        return Bank.Accounts.AddOwner(row.issuer_identifier, amount, 'pop_bank refund')
    end

    -- 2. Crédit du bénéficiaire.
    local credited
    if orderJob then
        credited = Bank.Company.Add(orderJob, amount, 'pop_bank cheque')
    else
        credited = Bank.Accounts.Add(src, amount, 'pop_bank cheque')
    end
    if not credited then
        refundIssuer()
        revertClaim()
        return false, orderJob and 'company_unavailable' or 'error'
    end

    -- 3. Retrait de l'objet chèque.
    if not Bank.Items.Remove(src, held) then
        if orderJob then Bank.Company.Remove(orderJob, amount, 'pop_bank refund')
        else Bank.Accounts.Remove(src, amount, 'pop_bank refund') end
        refundIssuer()
        revertClaim()
        return false, 'check_not_held'
    end

    local receiverOwner = orderJob and ('company_' .. orderJob) or ctx.identifier
    local issuerDisplay = held.meta.issuerCompanyLabel or row.account_number
    Bank.AddHistory(issuerOwner, 'cheque_out', amount, row.receiver_name, nil, 0, nil)
    Bank.AddHistory(receiverOwner, 'cheque_in', amount, issuerDisplay, nil,
        orderJob and (Bank.Company.Get(orderJob) or 0) or Bank.Accounts.Get(src), src)
    Bank.Notify(src, L('check_cashed', Bank.Money(amount)), 'success')
    Bank.Log('log_cheque_cashed', {
        log_amount = Bank.Money(amount), log_target = row.receiver_name, log_note = checkId,
    }, src)
    return true, Bank.BuildState(src, ctx.identifier, ctx.session)
end)

------------------------------------------------------------------------
-- Écriture (chéquier porté, depuis l'inventaire : pas de session)
------------------------------------------------------------------------

Bank.Register('pop_bank:chequeInfo', {
    args = function(ref)
        if type(ref) ~= 'string' then return nil, 'checkbook_missing' end
        return { ref = ref }
    end,
}, function(ctx, a)
    local info, err = Bank.ChequeInfo(ctx.src, a.ref)
    if not info then return false, err end
    return true, info
end)

local function newCheckId()
    for _ = 1, 5 do
        local id = ('CHK-%d-%d'):format(os.time(), math.random(1000, 9999))
        local exists = Bank.Sql.scalar('SELECT 1 FROM banking_checks WHERE unique_check_id = ?', { id })
        if exists == nil then return id end
    end
    return nil
end

Bank.Register('pop_bank:writeCheque', {
    args = function(ref, payee, amount, memo)
        if type(ref) ~= 'string' then return nil, 'checkbook_missing' end
        payee = Bank.CleanText(payee, 60)
        if not payee or utf8.len(payee) < 2 then return nil, 'cheque_invalid_payee' end
        local n = Bank.ValidAmount(amount)
        if not n then return nil, 'invalid_amount' end
        if memo ~= nil and type(memo) ~= 'string' then return nil, 'error' end
        return { ref = ref, payee = payee, amount = n, memo = Bank.CleanText(memo or '', 60) }
    end,
    lock = true,
}, function(ctx, a)
    local src = ctx.src
    if not Bank.ChequeWriteEnabled() then return false, 'cheques_disabled' end
    local book = Bank.Items.Find(src, 'checkbook', a.ref) or Bank.Items.Find(src, 'checkbook_company', a.ref)
    if not book then return false, 'checkbook_missing' end

    local meta = {}
    for k, v in pairs(book.meta) do meta[k] = v end
    local issued = math.floor(tonumber(meta.chequesIssued) or 0)
    local max = Config.Cheques.PerCheckbook
    if issued >= max then return false, 'checkbook_empty', { max } end

    -- Entreprise émettrice lue dans la meta du chéquier, jamais envoyée par le client.
    local company, companyLabel
    if book.name == 'checkbook_company' then
        company = meta.company
        if not Bank.ValidJob(company) then return false, 'check_invalid' end
        companyLabel = tostring(meta.companyLabel or company)
    end

    local accountNumber = Bank.GetAccountNumber(company and ('company_' .. company) or ctx.identifier)
    local checkId = accountNumber and newCheckId()
    if not checkId then return false, 'error' end

    local insertId = Bank.Sql.insert([[INSERT INTO banking_checks
        (unique_check_id, issuer_identifier, account_number, receiver_name, issuer_company, amount, status)
        VALUES (?, ?, ?, ?, ?, ?, 'active')]],
        { checkId, ctx.identifier, accountNumber, a.payee, company, a.amount })
    if not insertId then return false, 'error' end

    local given = Bank.Items.Give(src, 'check', {
        checkId = checkId,
        beneficiaire = a.payee,
        montant = a.amount,
        numeroCompte = accountNumber,
        issuerCompany = company,
        issuerCompanyLabel = companyLabel,
        motif = a.memo,
    })
    if not given then
        Bank.Sql.update('DELETE FROM banking_checks WHERE id = ?', { insertId })
        return false, 'inventory_full'
    end

    meta.chequesIssued = issued + 1
    if meta.chequesIssued >= max then
        Bank.Items.Remove(src, book)
        Bank.Notify(src, L('checkbook_thrown'), 'info')
    else
        Bank.Items.SetMeta(src, book, meta)
    end

    Bank.Log('log_cheque_created', {
        log_amount = Bank.Money(a.amount), log_target = a.payee, log_note = a.memo ~= '' and a.memo or checkId,
    }, src)
    Bank.Debug('cheque %s written by %s', checkId, src)
    return true, { id = checkId, amount = a.amount }
end)
