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

-- TEMPORAIRE (réglage des patins) :
--   /patins reset                     -> refait le calibrage automatique
--   /patins <left|right|both> x y z rx ry rz -> valeurs manuelles (gardées sur ce PC)
--   /patins hauteur 1.06              -> hauteur du patineur au-dessus de la glace (en direct)
RegisterCommand('patins', function(_, args)
    if args[1] == 'hauteur' then
        local h = tonumber(args[2])
        if h then Config.Skate.RideHeight = h end
        return print(('[pop_iceskate] RideHeight = %.3f'):format(Config.Skate.RideHeight))
    end
    if args[1] == 'reset' then
        print('[pop_iceskate] recalibrage des patins')
        return Ice.Recalibrate()
    end
    local v = {}
    for i = 2, 7 do v[#v + 1] = tonumber(args[i]) or 0.0 end
    local side = args[1]
    local sides = side == 'left' and { 'left' } or side == 'right' and { 'right' } or { 'left', 'right' }
    for _, sd in ipairs(sides) do
        Ice.SetSkateValues(sd, vector3(v[1], v[2], v[3]), vector3(v[4], v[5], v[6]))
        print(('[pop_iceskate] %s offset = vector3(%.3f, %.3f, %.3f), rotation = vector3(%.1f, %.1f, %.1f)')
            :format(sd, v[1], v[2], v[3], v[4], v[5], v[6]))
    end
end, false)

TriggerEvent('chat:addSuggestion', '/patins', 'Régler les patins (test) : reset, hauteur h, ou left/right/both x y z rx ry rz', {
    { name = 'mode', help = 'reset, hauteur, left, right ou both' },
    { name = 'x' }, { name = 'y' }, { name = 'z' }, { name = 'rx' }, { name = 'ry' }, { name = 'rz' },
})
