-- Vérifie le droit d'ouvrir la vitrine. Le client ne décide jamais seul.

RegisterNetEvent('pop_showcase:server:request', function()
    local src = source
    if type(src) ~= 'number' or src <= 0 then return end

    local allowed = (not Config.AdminOnly) or IsPlayerAceAllowed(src, Config.Ace)
    -- Même contrôle admin que le reste du serveur (groupes ESX owner / superadmin / admin, identifiants listés).
    if not allowed and GetResourceState('pop_admin') == 'started' then
        local ok, isAdmin = pcall(function() return exports.pop_admin:IsAdmin(src) end)
        allowed = ok and isAdmin == true
    end
    if Config.Debug then
        print(('[pop_showcase] %s (%d) : %s'):format(GetPlayerName(src) or '?', src, allowed and 'ouvert' or 'refusé'))
    end
    TriggerClientEvent('pop_showcase:client:open', src, allowed)
end)
