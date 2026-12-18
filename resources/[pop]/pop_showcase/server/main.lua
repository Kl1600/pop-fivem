-- Vérifie le droit d'ouvrir la vitrine. Le client ne décide jamais seul.

RegisterNetEvent('pop_showcase:server:request', function()
    local src = source
    if type(src) ~= 'number' or src <= 0 then return end

    local allowed = (not Config.AdminOnly) or IsPlayerAceAllowed(src, Config.Ace)
    if Config.Debug then
        print(('[pop_showcase] %s (%d) : %s'):format(GetPlayerName(src) or '?', src, allowed and 'ouvert' or 'refusé'))
    end
    TriggerClientEvent('pop_showcase:client:open', src, allowed)
end)
