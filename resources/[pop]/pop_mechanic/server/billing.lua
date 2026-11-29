-- luacheck: globals Mechanic
-- Factures : clients proches, envoi, réponse (espèces / carte / refus), expirations.
-- Le total est toujours recalculé avec les montants du devis serveur.

local lastInvoiceId = 0
local MAX_PLAYERS = 8
local MAX_LINES = 20

local function online(src)
    return src ~= nil and GetPlayerName(src) ~= nil
end

local function distance(a, b)
    local pa, pb = Bridge.GetCoords(a), Bridge.GetCoords(b)
    if not pa or not pb then return math.huge end
    return #(pa - pb)
end

--- Clôture une facture et prévient le client et le mécano.
function Mechanic.CloseInvoice(id, reason)
    local inv = Mechanic.invoices[id]
    if not inv then return end
    Mechanic.invoices[id] = nil
    for _, target in ipairs({ inv.target, inv.mechanic }) do
        if online(target) then
            TriggerClientEvent('pop_mechanic:client:invoiceClosed', target, id, reason, inv.total)
        end
    end
    Mechanic.Log('invoice %d closed: %s (%d)', id, reason, inv.total)
end

--- Vrai si le joueur a une facture en attente (comme client ou comme mécano).
local function hasPending(src)
    for _, inv in pairs(Mechanic.invoices) do
        if inv.target == src or inv.mechanic == src then return true end
    end
    return false
end

local function hasKey(target, plate)
    if not plate or GetResourceState('pop_vehiclepersistence') ~= 'started' then return false end
    local ok, res = pcall(function() return exports.pop_vehiclepersistence:PlayerHasKey(target, plate) end)
    return ok and res == true
end

Callback.Register('pop_mechanic:getNearbyPlayers', function(src)
    if not Mechanic.CanWork(src) then return {} end
    Mechanic.PurgeQuotes()
    local quote = Mechanic.QuoteOf(src)
    local near = {}
    for _, p in ipairs(Bridge.GetPlayers()) do
        local id = tonumber(p)
        if id and id ~= src then
            local d = distance(src, id)
            if d <= Config.Distance.invoice then near[#near + 1] = { id = id, d = d } end
        end
    end
    table.sort(near, function(a, b) return a.d < b.d end)
    local out = {}
    for i = 1, math.min(#near, MAX_PLAYERS) do
        local id = near[i].id
        out[i] = {
            id = id,
            name = Bridge.GetName(id) or GetPlayerName(id) or tostring(id),
            hasKey = quote ~= nil and hasKey(id, quote.plate),
        }
    end
    return out
end)

--- lineIds : 1 à 20 entiers distincts présents dans le devis. Renvoie les lignes triées, ou nil.
local function pickLines(quote, lineIds)
    if type(lineIds) ~= 'table' then return nil end
    local n = #lineIds
    if n < 1 or n > MAX_LINES then return nil end
    local count = 0
    for _ in pairs(lineIds) do count = count + 1 end
    if count ~= n then return nil end -- table non séquentielle
    local seen, lines = {}, {}
    for _, lid in ipairs(lineIds) do
        if math.type(lid) ~= 'integer' or seen[lid] or not quote.lines[lid] then return nil end
        seen[lid] = true
        lines[#lines + 1] = quote.lines[lid]
    end
    table.sort(lines, function(a, b) return a.id < b.id end)
    return lines
end

Callback.Register('pop_mechanic:sendInvoice', function(src, quoteId, lineIds, target)
    if not Mechanic.CanWork(src) then return false, Mechanic.WorkError(src) end
    local allowed, left = Mechanic.Cooldown(src, 'invoice', Config.Billing.cooldown)
    if not allowed then return false, 'cooldown', left end

    local quote = math.type(quoteId) == 'integer' and Mechanic.quotes[quoteId]
    if not quote or quote.mechanic ~= src then return false, 'quote_expired' end
    if quote.expires <= os.time() then
        Mechanic.quotes[quoteId] = nil
        return false, 'quote_expired'
    end
    if quote.billed then return false, 'quote_billed' end

    local lines = pickLines(quote, lineIds)
    if not lines then return false, 'invoice_empty' end
    if target == src then return false, 'invoice_self' end
    if math.type(target) ~= 'integer' or not Bridge.GetPlayer(target) then return false, 'error' end
    if distance(src, target) > Config.Distance.invoice then return false, 'customer_far' end
    if hasPending(target) or hasPending(src) then return false, 'invoice_pending' end

    local total, copy = 0, {}
    for i, l in ipairs(lines) do
        total = total + l.amount
        copy[i] = { id = l.id, type = l.type, wheel = l.wheel, amount = l.amount }
    end
    if total <= 0 then return false, 'invoice_empty' end

    lastInvoiceId = lastInvoiceId + 1
    local id = lastInvoiceId
    local timeout = math.max(1, math.floor(tonumber(Config.Billing.timeout) or 60))
    Mechanic.invoices[id] = {
        id = id, quoteId = quote.id, mechanic = src, target = target, plate = quote.plate,
        lines = copy, total = total, expires = os.time() + timeout,
    }

    local garage = Mechanic.GarageAt(src)
    TriggerClientEvent('pop_mechanic:client:invoice', target, {
        id = id,
        mechanic = Bridge.GetName(src) or GetPlayerName(src),
        garage = garage and Config.Garages[garage].label or nil,
        plate = quote.plate,
        lines = copy,
        wheels = quote.wheels,
        total = total,
        timeout = timeout,
        accounts = Config.Billing.accounts,
    })
    SetTimeout(timeout * 1000, function()
        local inv = Mechanic.invoices[id]
        if inv then Mechanic.CloseInvoice(id, 'expired') end
    end)
    Mechanic.Log('invoice %d sent by %s to %s: %d (%s)', id, src, target, total, quote.plate)
    return true
end)

local function validAccount(choice)
    for _, a in ipairs(Config.Billing.accounts) do
        if a == choice then return true end
    end
    return false
end

Callback.Register('pop_mechanic:answerInvoice', function(src, invoiceId, choice)
    local inv = math.type(invoiceId) == 'integer' and Mechanic.invoices[invoiceId]
    if not inv or inv.target ~= src then return false, 'invoice_cancelled' end
    if os.time() > inv.expires then
        Mechanic.CloseInvoice(invoiceId, 'expired')
        return false, 'invoice_expired'
    end
    if choice == 'refuse' then
        Mechanic.CloseInvoice(invoiceId, 'refused')
        return true
    end
    if type(choice) ~= 'string' or not validAccount(choice) then return false, 'error' end

    local mech = inv.mechanic
    if not online(mech) or not Mechanic.IsMechanic(mech) then
        Mechanic.CloseInvoice(invoiceId, 'cancelled')
        return false, 'invoice_cancelled'
    end
    if distance(src, mech) > Config.Distance.invoice * 2 then return false, 'customer_far' end

    local paid = Bridge.RemoveMoney(src, choice, inv.total, 'pop_mechanic invoice')
    if not paid then
        -- La facture reste ouverte, sauf si elle a expiré pendant le paiement.
        if os.time() > inv.expires then Mechanic.CloseInvoice(invoiceId, 'expired') end
        return false, 'not_enough_money'
    end

    -- Partage : part du mécano, reste à la société ; dépôt raté = tout au mécano.
    local share = math.floor(inv.total * (tonumber(Config.Billing.mechanicShare) or 0))
    share = math.max(0, math.min(share, inv.total))
    local rest = inv.total - share
    local toMechanic = share
    if rest > 0 and not Mechanic.DepositSociety(rest) then toMechanic = toMechanic + rest end
    if toMechanic > 0 and not Bridge.AddMoney(mech, 'bank', toMechanic, 'pop_mechanic share') then
        print(('[pop_mechanic] invoice %d: could not pay %d to mechanic %s'):format(invoiceId, toMechanic, mech))
    end

    local quote = Mechanic.quotes[inv.quoteId]
    if quote then quote.billed = true end

    local total, plate = inv.total, inv.plate
    Mechanic.CloseInvoice(invoiceId, 'paid')
    TriggerEvent('pop_mechanic:invoicePaid', mech, src, total, plate)
    Mechanic.Log('invoice %d paid by %s (%s): %d, mechanic %d', invoiceId, src, choice, total, toMechanic)
    return true
end)
