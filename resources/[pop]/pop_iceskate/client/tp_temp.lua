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

-- TEMPORAIRE (placement de la loueuse) :
--   /loueuse                     -> la met à tes pieds, tournée dans la direction où tu regardes
--   /loueuse avant|arriere 0.2   -> la décale vers l'avant / l'arrière (de son point de vue)
--   /loueuse gauche|droite 0.2   -> la décale sur le côté
--   /loueuse haut|bas 0.05       -> hauteur
--   /loueuse tourne 10           -> la tourne (degrés, négatif = l'autre sens)
-- Chaque fois, la valeur à recopier dans config.lua (counter.coords) s'affiche en F8.
RegisterCommand('loueuse', function(_, args)
    local index = 1
    local rink = Config.Rinks[index]
    if not rink then return end
    local c = rink.counter.coords
    local pos, heading = vector3(c.x, c.y, c.z), c.w
    local mode, v = args[1], tonumber(args[2]) or 0.1
    local h = math.rad(heading)
    local fwd, right = vector3(-math.sin(h), math.cos(h), 0.0), vector3(math.cos(h), math.sin(h), 0.0)
    if not mode then
        local ped = PlayerPedId()
        pos, heading = GetEntityCoords(ped), GetEntityHeading(ped)
    elseif mode == 'avant' then pos = pos + fwd * v
    elseif mode == 'arriere' then pos = pos - fwd * v
    elseif mode == 'droite' then pos = pos + right * v
    elseif mode == 'gauche' then pos = pos - right * v
    elseif mode == 'haut' then pos = pos + vector3(0.0, 0.0, v)
    elseif mode == 'bas' then pos = pos - vector3(0.0, 0.0, v)
    elseif mode == 'tourne' then heading = (heading + (tonumber(args[2]) or 10.0)) % 360.0
    else
        return print('[pop_iceskate] /loueuse [avant|arriere|gauche|droite|haut|bas <m> | tourne <deg>]')
    end
    Ice.PlaceClerk(index, pos, heading)
    local line = ('coords = vector4(%.2f, %.2f, %.2f, %.1f),'):format(pos.x, pos.y, pos.z, heading)
    print('[pop_iceskate] loueuse : ' .. line)
    Ice.Notify(line, 'info')
end, false)

TriggerEvent('chat:addSuggestion', '/loueuse', 'Placer la loueuse (test) : sans argument = à tes pieds', {
    { name = 'mode', help = 'avant, arriere, gauche, droite, haut, bas ou tourne' },
    { name = 'valeur', help = 'mètres (0.1 par défaut) ou degrés' },
})

-- TEMPORAIRE : /coords -> ta position et la direction où tu regardes, au format config.lua.
-- Affiché en F8 + notification, et copié dans le presse-papiers.
RegisterCommand('coords', function()
    local ped = PlayerPedId()
    local p = GetEntityCoords(ped)
    local cam = GetGameplayCamRot(2).z % 360.0
    local line = ('vector4(%.2f, %.2f, %.2f, %.1f)'):format(p.x, p.y, p.z, GetEntityHeading(ped))
    print(('[pop_iceskate] coords : %s  -- caméra : %.1f'):format(line, cam))
    Ice.Notify(line, 'info')
    -- The game page only gets the clipboard while it has focus: focus for a moment, copy, release.
    SetNuiFocus(true, false)
    SendNUIMessage({ action = 'ice:copy', text = line })
    SetTimeout(500, function() SetNuiFocus(false, false) end)
end, false)

RegisterNUICallback('ice:copied', function(_, cb)
    SetNuiFocus(false, false)
    cb('ok')
end)

TriggerEvent('chat:addSuggestion', '/coords', 'Position + direction du regard (copiée dans le presse-papiers)')

-- TEMPORAIRE : /noel legion | /noel mirror -> TP sur la map de Noël (comparaison).
RegisterCommand('noel', function(_, args)
    TriggerServerEvent('pop_iceskate:server:tpSpot', args[1] == 'mirror' and 'mirror' or 'legion')
end, false)

TriggerEvent('chat:addSuggestion', '/noel', 'TP map de Noël (test)', {
    { name = 'lieu', help = 'legion ou mirror' },
})

RegisterNetEvent('pop_iceskate:client:tpSpot', function(spot)
    local ped = PlayerPedId()
    DoScreenFadeOut(300)
    while not IsScreenFadedOut() do Wait(0) end
    RequestCollisionAtCoord(spot.x, spot.y, spot.z)
    SetEntityCoords(ped, spot.x, spot.y, spot.z, false, false, false, false)
    local timeout = GetGameTimer() + 3000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < timeout do Wait(0) end
    DoScreenFadeIn(300)
end)

-- TEMPORAIRE (placement du marché de Noël) :
--   /marche ici                  -> centre de la glace à tes pieds, orienté comme ton regard
--   /marche avant|arriere|gauche|droite 1.0, /marche haut|bas 0.1, /marche tourne 5
-- Le marché, la zone de glisse et la loueuse suivent en direct. La valeur à recopier dans
-- config.lua (Config.Market.anchor) s'affiche en F8.
RegisterCommand('marche', function(_, args)
    local m = Config.Market
    local a = m.anchor
    local pos, heading = vector3(a.x, a.y, a.z), a.w
    local mode, v = args[1], tonumber(args[2]) or 1.0
    local h = math.rad(heading)
    local fwd, right = vector3(-math.sin(h), math.cos(h), 0.0), vector3(math.cos(h), math.sin(h), 0.0)
    if mode == 'ici' then
        local ped = PlayerPedId()
        pos, heading = GetEntityCoords(ped), GetEntityHeading(ped)
    elseif mode == 'avant' then pos = pos + fwd * v
    elseif mode == 'arriere' then pos = pos - fwd * v
    elseif mode == 'droite' then pos = pos + right * v
    elseif mode == 'gauche' then pos = pos - right * v
    elseif mode == 'haut' then pos = pos + vector3(0.0, 0.0, tonumber(args[2]) or 0.1)
    elseif mode == 'bas' then pos = pos - vector3(0.0, 0.0, tonumber(args[2]) or 0.1)
    elseif mode == 'tourne' then heading = (heading + (tonumber(args[2]) or 5.0)) % 360.0
    else
        return print('[pop_iceskate] /marche ici | avant|arriere|gauche|droite|haut|bas <m> | tourne <deg>')
    end
    m.anchor = vector4(pos.x, pos.y, pos.z, heading)
    local z = Config.Rinks[1].zone
    z.center, z.heading = vector3(pos.x, pos.y, pos.z + 0.2), heading
    local clerk = Config.MarketPoint(-26.14, 8.21, 0.2, 6.3)
    Ice.PlaceClerk(1, clerk.xyz, clerk.w)
    Ice.RespawnMarket()
    local line = ('anchor = vector4(%.2f, %.2f, %.2f, %.1f),'):format(pos.x, pos.y, pos.z, heading)
    print('[pop_iceskate] marché : ' .. line)
    Ice.Notify(line, 'info')
end, false)

TriggerEvent('chat:addSuggestion', '/marche', 'Placer le marché de Noël (test)', {
    { name = 'mode', help = 'ici, avant, arriere, gauche, droite, haut, bas ou tourne' },
    { name = 'valeur', help = 'mètres ou degrés' },
})
