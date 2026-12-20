-- TEMPORAIRE (tests) : reçoit le /patinoire validé par le serveur. Fondu noir de 300 ms, puis
-- placement à 2 m devant le comptoir. À supprimer avec server/tp_temp.lua.

-- Commande déclarée ici : le chat liste toujours les commandes client. Le serveur valide le droit.
RegisterCommand('patinoire', function(_, args)
    TriggerServerEvent('pop_iceskate:server:tpTemp', tonumber(args[1]) or 1)
end, false)

TriggerEvent('chat:addSuggestion', '/patinoire', 'TP au comptoir de la patinoire (test)', {
    { name = 'n', help = 'numéro de patinoire (1 par défaut)' },
})

RegisterNetEvent('pop_iceskate:client:tpTemp', function(index)
    local rink = Config.Rinks[index]
    if not rink then return end
    local c = rink.counter.coords
    local h = math.rad(c.w)
    local x, y = c.x - math.sin(h) * 2.0, c.y + math.cos(h) * 2.0
    local ped = PlayerPedId()

    DoScreenFadeOut(300)
    while not IsScreenFadedOut() do Wait(0) end
    RequestCollisionAtCoord(x, y, c.z)
    SetEntityCoords(ped, x, y, c.z, false, false, false, false)
    SetEntityHeading(ped, (c.w + 180.0) % 360.0)
    local timeout = GetGameTimer() + 3000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < timeout do Wait(0) end
    DoScreenFadeIn(300)
end)
