-- TEMPORAIRE (tests) : /patinoire [numéro de patinoire] téléporte au comptoir. Admins seulement
-- (ACE pop.admin ou groupe admin). À supprimer avec client/tp_temp.lua et les 2 lignes du fxmanifest.

RegisterCommand('patinoire', function(src, args)
    if src == 0 or not Bridge.IsAdmin(src) then return end
    local index = math.tointeger(tonumber(args[1])) or 1
    local rink = Config.Rinks[index]
    if not rink then return end
    TriggerClientEvent('pop_iceskate:client:tpTemp', src, index)
end, false)
