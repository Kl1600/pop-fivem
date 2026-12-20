-- pop_license : examen pratique côté client. Affichage seulement : checkpoint natif, blip GPS, HUD.
-- Le serveur relève les fautes et décide de la fin. Boucle de vitesse (250 ms) seulement pendant l'examen.

local P = Config.Practical
local SPEED_FACTOR = Config.SpeedUnit == 'mph' and 2.236936 or 3.6
local ACCENT = { r = 0x56, g = 0x95, b = 0xC8, a = 160 }

local exam = nil -- { licType, netId, veh, checkpoint, blip }

local function clearMarker()
    if not exam then return end
    if exam.checkpoint then DeleteCheckpoint(exam.checkpoint) end
    if exam.blip and DoesBlipExist(exam.blip) then
        SetBlipRoute(exam.blip, false)
        RemoveBlip(exam.blip)
    end
    exam.checkpoint, exam.blip = nil, nil
end

local function setMarker(coords)
    clearMarker()
    local x, y, z = coords.x + 0.0, coords.y + 0.0, coords.z + 0.0
    exam.checkpoint = CreateCheckpoint(47, x, y, z, x, y, z, P.Radius + 0.0, ACCENT.r, ACCENT.g, ACCENT.b, ACCENT.a, 0)
    exam.blip = AddBlipForCoord(x, y, z)
    SetBlipColour(exam.blip, 3)
    SetBlipRoute(exam.blip, true)
    SetBlipRouteColour(exam.blip, 3)
end

local function speedLoop()
    CreateThread(function()
        local last = -1
        while exam do
            local veh = exam.veh
            if veh and DoesEntityExist(veh) then
                local speed = math.floor(GetEntitySpeed(veh) * SPEED_FACTOR + 0.5)
                if speed ~= last then
                    last = speed
                    SendNUIMessage({ action = 'exam', speed = speed })
                end
            end
            Wait(250)
        end
    end)
end

function PopLicense.StartPractical(licType)
    if exam then return PopLicense.Error('exam_running') end
    local ok, data, args = Callback.Await('pop_license:startPractical', licType)
    if not ok then return PopLicense.Error(data, args) end

    exam = { licType = licType, netId = data.netId }
    DoScreenFadeOut(300)
    local timeout = GetGameTimer() + 5000
    while not IsScreenFadedOut() and GetGameTimer() < timeout do Wait(10) end
    timeout = GetGameTimer() + 5000
    while not NetworkDoesNetworkIdExist(data.netId) and GetGameTimer() < timeout do Wait(50) end

    local veh = NetworkDoesNetworkIdExist(data.netId) and NetToVeh(data.netId) or 0
    if exam and veh ~= 0 and DoesEntityExist(veh) then
        exam.veh = veh
        TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
        SetVehicleEngineOn(veh, true, true, false)
        SetVehicleFuelLevel(veh, 100.0)
    end
    DoScreenFadeIn(300)
    if not exam then return end -- terminé pendant le fondu

    Bridge.Notify(L('exam_started'), 'info', 8000)
    setMarker(data.first)
    SendNUIMessage({
        action = 'exam', show = true, label = L('lic_' .. licType),
        index = 1, total = data.total, faults = 0, maxFaults = data.maxFaults,
        limit = data.limit, unit = Config.SpeedUnit == 'mph' and 'mph' or 'kmh', timeLeft = data.timeLimit,
    })
    speedLoop()
end

RegisterNetEvent('pop_license:client:checkpoint', function(index, total, coords, limit)
    if not exam or type(coords) ~= 'table' then return end
    if not exam.veh then
        local veh = NetworkDoesNetworkIdExist(exam.netId) and NetToVeh(exam.netId) or 0
        if veh ~= 0 then exam.veh = veh end
    end
    setMarker(coords)
    SendNUIMessage({ action = 'exam', index = index, total = total, limit = limit })
end)

RegisterNetEvent('pop_license:client:fault', function(kind, faults, max)
    if not exam then return end
    SendNUIMessage({ action = 'exam', faults = faults, maxFaults = max, flash = true })
    SendNUIMessage({ action = 'sound', name = 'fault', volume = 0.2 })
    Bridge.Notify(L(kind == 'damage' and 'fault_damage' or 'fault_speed'), 'warning')
end)

RegisterNetEvent('pop_license:client:warn', function(key, seconds)
    if not exam or key ~= 'warn_return' then return end
    Bridge.Notify(L(key, tonumber(seconds) or 0), 'warning')
end)

RegisterNetEvent('pop_license:client:examEnd', function(passed, reason, licType)
    if not exam then return end
    local veh = exam.veh
    clearMarker()
    exam = nil
    SendNUIMessage({ action = 'exam', show = false })
    local ped = PlayerPedId()
    if veh and DoesEntityExist(veh) and GetVehiclePedIsIn(ped, false) == veh then
        TaskLeaveVehicle(ped, veh, 0)
    end
    if passed then
        Bridge.Notify(L('exam_passed', L('lic_' .. tostring(licType))), 'success')
    else
        Bridge.Notify(L(type(reason) == 'string' and reason or 'error'), 'error')
    end
end)

if Config.AbandonCommand then
    RegisterCommand(Config.AbandonCommand, function()
        if exam then Callback.Await('pop_license:abandon') end
    end, false)
    TriggerEvent('chat:addSuggestion', '/' .. Config.AbandonCommand, L('cmd_abandon_help'))
end

-- Relevé des parcours (Config.Debug seulement, admin vérifié par le serveur) : position dans la console F8.
if Config.Debug then
    RegisterCommand('pop_license_pos', function()
        if not Callback.Await('pop_license:debugPos') then return end
        local c = GetEntityCoords(PlayerPedId())
        print(('vector3(%.1f, %.1f, %.1f)'):format(c.x, c.y, c.z))
    end, false)
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() or not exam then return end
    clearMarker()
    exam = nil
    DoScreenFadeIn(0)
end)
