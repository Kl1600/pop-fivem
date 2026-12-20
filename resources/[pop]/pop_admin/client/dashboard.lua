-- =====================================================================
--  TABLEAU DE BORD, « EN SERVICE », LOGS DISCORD (relais NUI <-> serveur)
--  Aucun thread : l'actualisation automatique est un timer NUI, actif
--  seulement tant que l'écran du tableau de bord est affiché.
-- =====================================================================
local dutyAsked = false -- vrai entre un dutySet et la réponse du serveur (notification seulement dans ce cas)

-- ---------- Tableau de bord ----------
RegisterNUICallback('dashRequest', function(_, cb)
    TriggerServerEvent('pop_admin:dash:request')
    cb({})
end)

RegisterNetEvent('pop_admin:dash:data', function(data)
    if type(data) ~= 'table' then return end
    if data.duty ~= nil then AdminSetDuty(data.duty) end
    AdminSend('dash', { data = data })
end)

-- ---------- En service ----------
RegisterNUICallback('dutySet', function(data, cb)
    dutyAsked = true
    TriggerServerEvent('pop_admin:duty:set', type(data) == 'table' and data.state == true)
    cb({})
end)

RegisterNetEvent('pop_admin:duty:state', function(state)
    state = state == true
    AdminSetDuty(state)
    AdminSend('duty', { state = state })
    if dutyAsked then
        dutyAsked = false
        AdminNotify(state and 'En service : tu reçois les reports' or 'Hors service', 'success')
    end
end)

-- ---------- Logs Discord ----------
RegisterNUICallback('discordRequest', function(_, cb)
    TriggerServerEvent('pop_admin:discord:request')
    cb({})
end)

RegisterNUICallback('discordTest', function(data, cb)
    local category = type(data) == 'table' and data.category
    if type(category) == 'string' and category ~= '' then
        TriggerServerEvent('pop_admin:discord:test', category)
    end
    cb({})
end)

RegisterNetEvent('pop_admin:discord:status', function(list)
    AdminSend('discord', { list = type(list) == 'table' and list or {} })
end)
