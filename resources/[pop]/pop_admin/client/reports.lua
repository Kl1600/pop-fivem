-- =====================================================================
--  REPORTS : relais staff (NUI <-> serveur), alertes, notifications joueur
--  La commande /report est enregistrée côté serveur ; ici seulement la
--  suggestion de chat. Aucun thread.
-- =====================================================================
local COMMAND = Config.Reports and Config.Reports.Command or 'report'

local function addSuggestion()
    TriggerEvent('chat:addSuggestion', '/' .. COMMAND, 'Contacter le staff', {
        { name = 'texte', help = 'Explique ton problème' },
    })
end

AddEventHandler('onClientResourceStart', function(res)
    if res == GetCurrentResourceName() or res == 'chat' then addSuggestion() end
end)

local function str(v)
    return v ~= nil and tostring(v) or ''
end

-- ---------- Staff : requêtes ----------
RegisterNUICallback('reportsRequest', function(data, cb)
    local scope = type(data) == 'table' and data.scope == 'history' and 'history' or 'open'
    TriggerServerEvent('pop_admin:reports:request', scope)
    cb({})
end)

RegisterNUICallback('reportGet', function(data, cb)
    local id = type(data) == 'table' and tonumber(data.id)
    if id then TriggerServerEvent('pop_admin:reports:get', id) end
    cb({})
end)

RegisterNUICallback('reportClaim', function(data, cb)
    local id = type(data) == 'table' and tonumber(data.id)
    if id then TriggerServerEvent('pop_admin:reports:claim', id) end
    cb({})
end)

RegisterNUICallback('reportReply', function(data, cb)
    local id = type(data) == 'table' and tonumber(data.id)
    local text = type(data) == 'table' and data.text
    if id and type(text) == 'string' and text ~= '' then
        TriggerServerEvent('pop_admin:reports:reply', id, text)
    end
    cb({})
end)

RegisterNUICallback('reportClose', function(data, cb)
    local id = type(data) == 'table' and tonumber(data.id)
    if id then TriggerServerEvent('pop_admin:reports:close', id) end
    cb({})
end)

-- ---------- Staff : réponses du serveur ----------
RegisterNetEvent('pop_admin:reports:list', function(scope, list, openCount)
    AdminSend('reports', { scope = scope, list = type(list) == 'table' and list or {}, openCount = tonumber(openCount) or 0 })
end)

RegisterNetEvent('pop_admin:reports:detail', function(report)
    if type(report) ~= 'table' then return end
    AdminSend('report', { data = report })
end)

-- Envoyé même menu fermé : la NUI garde le compteur de reports ouverts.
RegisterNetEvent('pop_admin:reports:update', function(report, openCount)
    AdminSend('reportUpdate', { data = report, openCount = tonumber(openCount) or 0 })
end)

-- Alerte (staff en service, filtré par le serveur) : notification + son.
RegisterNetEvent('pop_admin:reports:alert', function(kind, report)
    if type(report) ~= 'table' then return end
    local msg
    if kind == 'new' then
        msg = ('Nouveau report #%s de %s : %s'):format(str(report.id), str(report.name), str(report.preview))
    elseif kind == 'message' then
        msg = ('Report #%s : nouveau message de %s'):format(str(report.id), str(report.name))
    else
        return
    end
    AdminNotify(msg, 'info')
    PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
end)

-- ---------- Joueur (tous les joueurs, pas de test Admin.isAdmin) ----------
RegisterNetEvent('pop_admin:reports:player', function(kind, id, text, staff)
    if kind == 'sent' then
        AdminNotify(('Report #%s envoyé au staff'):format(str(id)), 'success')
    elseif kind == 'added' then
        AdminNotify(('Message ajouté à ton report #%s'):format(str(id)), 'success')
    elseif kind == 'claimed' then
        AdminNotify(('%s prend ton report en charge'):format(str(staff)), 'info')
    elseif kind == 'reply' then
        AdminNotify(('Staff (%s) : %s'):format(str(staff), str(text)), 'info', 12000)
        PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
    elseif kind == 'closed' then
        AdminNotify(('Ton report #%s est clôturé. Merci !'):format(str(id)), 'success')
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    TriggerEvent('chat:removeSuggestion', '/' .. COMMAND)
end)
