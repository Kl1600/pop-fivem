-- luacheck: globals Mech
-- Tablette de diagnostic (mécano) et ticket (client). Le Lua ne relaie que des ids et des choix.

local RES = GetCurrentResourceName()
local CHOICES = { cash = true, bank = true, refuse = true }

local received = {}      -- [invoiceId] = true : factures reçues en tant que client
local lastPlayers = {}   -- [id] = name : dernière liste getPlayers (nom pour invoice_sent)

local function toInt(v)
    v = tonumber(v)
    return v and math.tointeger(v) or nil
end

------------------------------------------------------------------------
-- Tablette
------------------------------------------------------------------------

function Mech.OpenTablet()
    if not Mech.quote then return end
    Mech.tablet = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'tablet:open', data = Mech.quote })
end

--- Ferme la tablette ; Mech.quote est gardé pour réparer et facturer plus tard.
function Mech.CloseTablet()
    SendNUIMessage({ action = 'tablet:close' })
    if Mech.tablet and not Mech.invoice then SetNuiFocus(false, false) end
    if Mech.Gesture.Current() == 'tablet' then Mech.Gesture.Stop(false) end
    Mech.tablet = false
end

------------------------------------------------------------------------
-- Ticket
------------------------------------------------------------------------

local function answer(id, choice)
    local ok, err, arg = Callback.Await('pop_mechanic:answerInvoice', id, choice)
    if ok == nil then err = 'error' end
    return ok == true, err, arg
end

RegisterNetEvent('pop_mechanic:client:invoice', function(invoice)
    if type(invoice) ~= 'table' or not toInt(invoice.id) then return end
    if Mech.tablet then Mech.CloseTablet() end
    received[invoice.id] = true
    Mech.invoice = invoice
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'ticket:open', data = invoice })
    Mech.Sound('print', false)
    Bridge.Notify(L('invoice_received'), 'info')

    -- Sécurité : rendre le focus si la même facture est encore affichée.
    local timeout = tonumber(invoice.timeout) or Config.Billing.timeout or 60
    SetTimeout((timeout + 5) * 1000, function()
        if Mech.invoice == invoice then
            Mech.invoice = nil
            if not Mech.tablet then SetNuiFocus(false, false) end
        end
    end)
end)

local CLOSED_TYPES = { paid = 'success', refused = 'error', expired = 'warning', cancelled = 'warning' }

RegisterNetEvent('pop_mechanic:client:invoiceClosed', function(invoiceId, reason, total)
    if not CLOSED_TYPES[reason] then return end
    local price = L('price', tonumber(total) or 0)

    if received[invoiceId] then
        -- Client : tampon puis disparition du ticket.
        received[invoiceId] = nil
        SendNUIMessage({ action = 'ticket:close', id = invoiceId, reason = reason })
        if Mech.invoice and Mech.invoice.id == invoiceId then
            Mech.invoice = nil
            if not Mech.tablet then SetNuiFocus(false, false) end
        end
        if reason == 'paid' then
            Bridge.Notify(L('invoice_paid_customer', price), 'success')
        elseif reason == 'refused' then
            Bridge.Notify(L('invoice_refused_customer'), 'info')
        else
            Bridge.Notify(L('invoice_' .. reason), 'warning')
        end
        return
    end

    -- Mécano.
    if reason == 'paid' then
        Bridge.Notify(L('invoice_paid_mechanic', price), 'success')
    elseif reason == 'refused' then
        Bridge.Notify(L('invoice_refused_mechanic'), 'error')
    else
        Bridge.Notify(L('invoice_' .. reason), 'warning')
    end
end)

------------------------------------------------------------------------
-- Échap / bouton fermer (le bridge a déjà rendu le focus)
------------------------------------------------------------------------

Bridge.OnUiClose(function()
    if Mech.invoice then
        local id = Mech.invoice.id
        local ok, err, arg = answer(id, 'refuse')
        if not ok then Mech.Error(err, arg) end
    elseif Mech.tablet then
        Mech.CloseTablet()
    end
end)

------------------------------------------------------------------------
-- Callbacks NUI
------------------------------------------------------------------------

RegisterNUICallback('getPlayers', function(_, cb)
    CreateThread(function()
        local players = Callback.Await('pop_mechanic:getNearbyPlayers')
        if type(players) ~= 'table' then players = {} end
        lastPlayers = {}
        for _, p in ipairs(players) do
            if type(p) == 'table' and p.id then lastPlayers[p.id] = p.name end
        end
        cb({ players = players })
    end)
end)

RegisterNUICallback('sendInvoice', function(data, cb)
    CreateThread(function()
        data = type(data) == 'table' and data or {}
        local quoteId, target = toInt(data.quoteId), toInt(data.target)
        local lines = {}
        if type(data.lines) == 'table' then
            for _, v in ipairs(data.lines) do
                local id = toInt(v)
                if id and #lines < 20 then lines[#lines + 1] = id end
            end
        end
        if not quoteId or not target or #lines == 0 then
            cb({ ok = false, error = 'invoice_empty' })
            return
        end

        local ok, err, arg = Callback.Await('pop_mechanic:sendInvoice', quoteId, lines, target)
        if not ok then
            cb({ ok = false, error = type(err) == 'string' and err or 'error', args = arg ~= nil and { arg } or nil })
            return
        end
        cb({ ok = true })
        Mech.Sound('print', false)
        Mech.CloseTablet()
        Bridge.Notify(L('invoice_sent', lastPlayers[target] or tostring(target)), 'success')
    end)
end)

RegisterNUICallback('answerInvoice', function(data, cb)
    CreateThread(function()
        data = type(data) == 'table' and data or {}
        local id, choice = toInt(data.id), data.choice
        if not id or not CHOICES[choice] then
            cb({ ok = false, error = 'error' })
            return
        end
        local ok, err, arg = answer(id, choice)
        -- La fermeture du ticket vient de pop_mechanic:client:invoiceClosed.
        cb(ok and { ok = true } or { ok = false, error = type(err) == 'string' and err or 'error', args = arg ~= nil and { arg } or nil })
    end)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    Mech.Sound(nil)
    if Mech.tablet or Mech.invoice then SetNuiFocus(false, false) end
end)
