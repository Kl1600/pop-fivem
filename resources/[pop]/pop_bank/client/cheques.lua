-- Utilisation d'un chéquier : pop_inventory (event pop_inventory:openNUIcheck, nom imposé par
-- pop_inventory/config/items_5.lua) ou autre inventaire (pop_bank:client:openCheque, envoyé par
-- le serveur après Bridge.RegisterUsableItem). Ouvre la NUI chèque.

local function openCheque(ref, info)
    if type(ref) ~= 'string' or type(info) ~= 'table' then return end
    if Bank.ui == 'bank' then Bank.Close() end
    Bank.ui = 'cheque'
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'cheque',
        ref = ref,
        holder = tostring(info.holder or ''),
        companyLabel = info.companyLabel,
        remaining = tonumber(info.remaining) or 0,
        currency = info.currency or Config.Currency,
    })
end

RegisterNetEvent('pop_inventory:openNUIcheck', function(item)
    if type(item) ~= 'table' or item.id == nil then return end
    local ref = 'pop:' .. tostring(item.id)
    Callback.Trigger('pop_bank:chequeInfo', function(ok, info, args)
        if ok == true then return openCheque(ref, info) end
        -- L'ancien checksystem ouvre déjà sa propre fenêtre : pas de double affichage.
        if info == 'cheques_disabled' and GetResourceState('checksystem') == 'started' then return end
        Bank.NotifyError(info, args)
    end, ref)
end)

RegisterNetEvent('pop_bank:client:openCheque', openCheque)
