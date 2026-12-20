-- =====================================================================
--  TÉLÉPORTATIONS SAUVEGARDÉES (liste partagée du staff, en base)
--  Le client n'envoie jamais sa position : le serveur la lit lui-même.
--  Seule exception : l'import unique des anciennes positions locales
--  (bornées et contrôlées côté serveur). Aucun thread permanent.
-- =====================================================================
local IMPORT_MAX = 50
local frozen = nil -- entité figée le temps du chargement du sol (libérée à l'arrêt de la ressource)

RegisterNUICallback('tpRequest', function(_, cb)
    TriggerServerEvent('pop_admin:tp:request')
    cb({})
end)

RegisterNUICallback('tpSave', function(data, cb)
    local label = type(data) == 'table' and data.label
    if type(label) == 'string' and label:match('%S') then
        TriggerServerEvent('pop_admin:tp:save', label)
    else
        AdminNotify('Donne un nom à la position', 'error')
    end
    cb({})
end)

RegisterNUICallback('tpGo', function(data, cb)
    local id = type(data) == 'table' and tonumber(data.id)
    if id then TriggerServerEvent('pop_admin:tp:go', id) end
    cb({})
end)

RegisterNUICallback('tpDelete', function(data, cb)
    local id = type(data) == 'table' and tonumber(data.id)
    if id then TriggerServerEvent('pop_admin:tp:delete', id) end
    cb({})
end)

-- Import unique des « Positions sauvegardées » (localStorage tab_admin_personas, vidé par la NUI).
RegisterNUICallback('tpImport', function(data, cb)
    local src = type(data) == 'table' and type(data.list) == 'table' and data.list or {}
    local list = {}
    for i = 1, math.min(#src, IMPORT_MAX) do
        local p = src[i]
        if type(p) == 'table' and type(p.label) == 'string' then
            local x, y, z = tonumber(p.x), tonumber(p.y), tonumber(p.z)
            if x and y and z then
                list[#list + 1] = { label = p.label, x = x + 0.0, y = y + 0.0, z = z + 0.0, h = (tonumber(p.h) or 0) + 0.0 }
            end
        end
    end
    if #list > 0 then TriggerServerEvent('pop_admin:tp:import', list) end
    cb({})
end)

RegisterNetEvent('pop_admin:tp:list', function(list, canManage)
    AdminSend('teleports', { list = type(list) == 'table' and list or {}, canManage = canManage == true })
end)

-- Seules coordonnées appliquées : celles envoyées par le serveur (venant de la base).
RegisterNetEvent('pop_admin:tp:apply', function(d)
    if type(d) ~= 'table' then return end
    local x, y, z, h = tonumber(d.x), tonumber(d.y), tonumber(d.z), tonumber(d.h) or 0.0
    if not (x and y and z) then return end
    AdminClose()

    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    local ent = ped
    if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
        ent = veh
        SetEntityCoords(veh, x + 0.0, y + 0.0, z + 0.0, false, false, false, false)
    else
        SetEntityCoords(ped, x + 0.0, y + 0.0, z + 0.0, false, false, false, true)
    end
    SetEntityHeading(ent, h + 0.0)
    AdminNotify(('Téléporté : %s'):format(tostring(d.label or '')), 'success')

    -- Attente ponctuelle du chargement du sol (2 s maximum) pour ne pas tomber à travers la carte.
    if Admin.noclip then return end
    frozen = ent
    CreateThread(function()
        FreezeEntityPosition(ent, true)
        RequestCollisionAtCoord(x + 0.0, y + 0.0, z + 0.0)
        local limit = GetGameTimer() + 2000
        while not HasCollisionLoadedAroundEntity(ent) and GetGameTimer() < limit do
            Wait(50)
        end
        if frozen == ent then frozen = nil end
        if not Admin.noclip and DoesEntityExist(ent) then FreezeEntityPosition(ent, false) end
    end)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if frozen and DoesEntityExist(frozen) then FreezeEntityPosition(frozen, false) end
    frozen = nil
end)
