-- pop_vehicleshop : essai. Véhicule réseau créé et supprimé par le serveur (SPEC section 14) ;
-- le client s'installe au volant, surveille l'essai et ramène le joueur au point de départ.
-- luacheck: globals VS TestDrive

TestDrive = { active = false, veh = nil, token = 0, returnPos = nil, returnHeading = 0.0 }

-- Point de départ de l'essai : coordonnées renvoyées par le serveur (point réellement utilisé),
-- sinon shop.testDrive, sinon le premier point de livraison.
local function startPoint(shop, start)
    if type(start) == 'table' or type(start) == 'vector4' or type(start) == 'vector3' then
        local x, y, z = tonumber(start.x), tonumber(start.y), tonumber(start.z)
        if x and y and z then return vec3(x, y, z) end
    end
    local p = shop.testDrive or (shop.delivery and shop.delivery[1])
    return p and vec3(p.x, p.y, p.z) or GetEntityCoords(PlayerPedId())
end

local function monitor(origin, veh, duration, token)
    CreateThread(function()
        local endsAt = GetGameTimer() + duration * 1000
        local seatDeadline = GetGameTimer() + 3000
        local seated = false
        local lastSec = duration

        while TestDrive.active and TestDrive.token == token do
            Wait(500)
            if not TestDrive.active or TestDrive.token ~= token then break end

            local ped = PlayerPedId()
            local now = GetGameTimer()
            local remaining = math.max(0, math.ceil((endsAt - now) / 1000))

            if VS.IsDead() then
                TestDrive.Stop(nil)
                break
            end
            if remaining <= 0 then
                TestDrive.Stop('test_ended')
                break
            end
            if #(GetEntityCoords(ped) - origin) > Config.TestDrive.MaxDistance then
                TestDrive.Stop('test_too_far')
                break
            end
            if DoesEntityExist(veh) and IsPedInVehicle(ped, veh, false) then
                seated = true
            elseif seated or now > seatDeadline then
                TestDrive.Stop('test_left')
                break
            end

            if remaining ~= lastSec then
                lastSec = remaining
                SendNUIMessage({ action = 'testdrive', show = true, remaining = remaining })
            end
        end
    end)
end

--- À appeler dans un thread, après l'accord du serveur (callback pop_vehicleshop:testDrive).
--- start (facultatif) : point d'essai renvoyé par le serveur (vector4 ou table x, y, z, w).
function TestDrive.Start(shop, model, colorIndex, duration, netId, start)
    if TestDrive.active then return end
    VS.busy = true
    TestDrive.active = true
    TestDrive.token = TestDrive.token + 1
    local token = TestDrive.token

    local ped = PlayerPedId()
    TestDrive.returnPos = GetEntityCoords(ped)
    TestDrive.returnHeading = GetEntityHeading(ped)
    TestDrive.veh = nil

    VS.FadeOut()
    local timeout = GetGameTimer() + 5000
    while not NetworkDoesEntityExistWithNetworkId(netId) and GetGameTimer() < timeout do Wait(50) end
    if TestDrive.token ~= token then return end -- arrêté entre-temps

    if not NetworkDoesEntityExistWithNetworkId(netId) then
        TestDrive.Stop('error')
        return
    end

    local veh = NetToVeh(netId)
    TestDrive.veh = veh
    NetworkRequestControlOfEntity(veh)
    VS.ApplyColor(veh, colorIndex)
    TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
    DoScreenFadeIn(VS.FADE_MS)

    Bridge.Notify(L('test_started', duration), 'info')
    SendNUIMessage({ action = 'testdrive', show = true, remaining = duration })
    monitor(startPoint(shop, start), veh, duration, token)
end

--- Fin de l'essai. reasonKey = clé de locale à notifier (nil : aucune).
--- instant = true à l'arrêt de la ressource (aucun Wait possible).
function TestDrive.Stop(reasonKey, instant)
    if not TestDrive.active then return end
    TestDrive.active = false
    TestDrive.token = TestDrive.token + 1

    if not instant then VS.FadeOut() end

    -- Retour au point de départ avant que le serveur ne supprime le véhicule.
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then ClearPedTasksImmediately(ped) end
    local pos = TestDrive.returnPos
    if pos then
        SetEntityCoords(ped, pos.x, pos.y, pos.z, false, false, false, false)
        SetEntityHeading(ped, TestDrive.returnHeading)
    end

    TriggerServerEvent('pop_vehicleshop:server:endTest')
    TestDrive.veh, TestDrive.returnPos = nil, nil

    SendNUIMessage({ action = 'testdrive', show = false })
    if instant then DoScreenFadeIn(0) else DoScreenFadeIn(VS.FADE_MS) end
    if reasonKey then Bridge.Notify(L(reasonKey), reasonKey == 'error' and 'error' or 'info') end
    VS.busy = false
end
