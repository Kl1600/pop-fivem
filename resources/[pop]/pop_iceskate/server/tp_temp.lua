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
