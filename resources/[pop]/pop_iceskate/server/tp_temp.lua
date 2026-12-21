-- TEMPORAIRE (tests) : /patinoire [numéro de patinoire] téléporte au comptoir. Staff seulement
-- (ACE pop.admin, groupe admin, ou tout groupe ESX autre que 'user'). La commande est déclarée
-- côté client (client/tp_temp.lua) pour apparaître dans le chat ; le serveur vérifie le droit ici.
-- À supprimer avec client/tp_temp.lua et les 2 lignes du fxmanifest.

local function isStaff(src)
    if Bridge.IsAdmin(src) then return true end
    local p = Bridge.GetPlayer(src)
    local ok, group = pcall(function() return p and p.getGroup and p.getGroup() end)
    return ok and type(group) == 'string' and group ~= 'user'
end

RegisterNetEvent('pop_iceskate:server:tpTemp', function(index)
    local src = source
    if not isStaff(src) then
        return TriggerClientEvent('pop_iceskate:client:notify', src, L('no_permission'), 'error')
    end
    index = math.tointeger(tonumber(index)) or 1
    if not Config.Rinks[index] then
        return TriggerClientEvent('pop_iceskate:client:notify', src, L('error'), 'error')
    end
    TriggerClientEvent('pop_iceskate:client:tpTemp', src, index)
end)

-- /noel legion|mirror : TP sur les maps de Noël Olentrix (comparaison). Staff seulement.
local SPOTS = {
    legion = vector4(196.24, -933.36, 29.20, 0.0),
    mirror = vector4(1372.00, -735.00, 66.60, 0.0),
}

RegisterNetEvent('pop_iceskate:server:tpSpot', function(name)
    local src = source
    if not isStaff(src) then
        return TriggerClientEvent('pop_iceskate:client:notify', src, L('no_permission'), 'error')
    end
    local spot = SPOTS[name]
    if not spot then return end
    TriggerClientEvent('pop_iceskate:client:tpSpot', src, spot)
end)
