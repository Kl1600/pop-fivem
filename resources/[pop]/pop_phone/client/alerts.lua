-- Alertes de service reçues par les joueurs du métier : notification, point sur la carte (supprimé par SetTimeout),
-- bannière dans le téléphone. Aucune boucle.

PhoneC = PhoneC or {}
PhoneC.Alerts = {}
local Al = PhoneC.Alerts

local blips = {} -- [id] = blip

local function serviceOf(id)
    for _, s in ipairs(Config.Services) do if s.id == id then return s end end
    return nil
end

local function remove(id)
    local b = blips[id]
    if b then
        if DoesBlipExist(b) then RemoveBlip(b) end
        blips[id] = nil
    end
end

--- Reçoit `pop_phone:client:alert` { id, service, from, text, x, y }.
function Al.Receive(data)
    if type(data) ~= 'table' or type(data.x) ~= 'number' or type(data.y) ~= 'number' then return end
    local s = serviceOf(data.service)
    local name = L('service_' .. tostring(data.service))
    Bridge.Notify(L('alert_received', name, data.text ~= '' and data.text or data.from), 'warning')
    if s then
        remove(data.id)
        local b = AddBlipForCoord(data.x + 0.0, data.y + 0.0, 0.0)
        SetBlipSprite(b, s.blip and s.blip.sprite or 1)
        SetBlipColour(b, s.blip and s.blip.color or 1)
        SetBlipScale(b, 1.0)
        SetBlipAsShortRange(b, false)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(L('alert_blip', name))
        EndTextCommandSetBlipName(b)
        blips[data.id] = b
        local id = data.id
        SetTimeout(Config.AlertBlipSeconds * 1000, function() remove(id) end)
    end
    PhoneC.Post('phone:alert', { id = data.id, service = data.service, from = data.from, text = data.text, x = data.x, y = data.y, open = PhoneC.IsOpen() })
end

function Al.Clear()
    for id in pairs(blips) do remove(id) end
end

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then Al.Clear() end
end)
