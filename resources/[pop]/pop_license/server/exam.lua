-- pop_license : examens pratiques. Le serveur crée le véhicule, relève les fautes et décide de la fin.
-- Une seule boucle (500 ms), lancée au premier examen et arrêtée quand il n'y en a plus.

local P = Config.Practical
local SPEED_FACTOR = Config.SpeedUnit == 'mph' and 2.236936 or 3.6
local START_GRACE = 10 -- s : le temps du fondu et de l'entrée dans le véhicule
local WARN_EVERY = 5   -- s
local loopRunning = false

local function routeOf(licType)
    local r = Config.Routes[Config.Licenses[licType].route]
    if type(r) ~= 'table' or #r < 2 then r = Config.Routes.city end
    return r
end

local function xyz(v)
    return { x = v.x, y = v.y, z = v.z }
end

local function countExams()
    local n = 0
    for _ in pairs(License.Exams) do n = n + 1 end
    return n
end

local function spawnBusy()
    local spawn = vector3(Config.School.Spawn.x, Config.School.Spawn.y, Config.School.Spawn.z)
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) and #(GetEntityCoords(veh) - spawn) < 4.0 then return true end
    end
    return false
end

local function deleteVehicle(veh)
    if veh and DoesEntityExist(veh) then DeleteEntity(veh) end
end

--- Fin d'examen. silent : déconnexion / unload (pas d'event client, véhicule supprimé tout de suite).
function License.EndExam(src, passed, reason, silent)
    local exam = License.Exams[src]
    if not exam then return end
    License.Exams[src] = nil
    if License.Busy[src] == exam.licType then License.Busy[src] = nil end

    if silent then
        deleteVehicle(exam.veh)
    else
        TriggerClientEvent('pop_license:client:examEnd', src, passed, reason, exam.licType)
        local veh = exam.veh
        SetTimeout(3000, function() deleteVehicle(veh) end)
    end

    if passed then
        License.Grant(src, exam.licType)
    else
        License.SetCooldown(exam.identifier, exam.licType)
        License.Log('log_failed', src, {
            License.LogField('log_type', L('lic_' .. exam.licType)),
            License.LogField('log_reason', L(reason)),
        })
    end
    TriggerEvent('pop_license:server:examFinished', src, exam.licType, passed == true, exam.faults, reason)
end

function License.ExamDropped(src)
    if License.Exams[src] then License.EndExam(src, false, 'fail_abandon', true) end
end

local function addFault(src, exam, kind, now)
    exam.lastFault[kind] = now
    exam.faults = exam.faults + 1
    TriggerClientEvent('pop_license:client:fault', src, kind, exam.faults, P.MaxFaults)
end

-- Contrôle d'un examen. Renvoie passed, reason pour terminer, ou nil pour continuer.
local function tick(src, exam)
    local veh = exam.veh
    if not DoesEntityExist(veh) then return false, 'fail_vehicle_destroyed' end

    local nowS, now = os.time(), GetGameTimer()
    local inGrace = nowS - exam.startedAt < START_GRACE
    if not inGrace and GetVehicleEngineHealth(veh) <= 0 then return false, 'fail_vehicle_destroyed' end
    if nowS - exam.startedAt > P.TimeLimit then return false, 'fail_time' end

    -- Conducteur
    local ped = GetPlayerPed(src)
    if ped ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
        exam.outSince, exam.lastWarn = nil, nil
    elseif not inGrace then
        exam.outSince = exam.outSince or nowS
        local out = nowS - exam.outSince
        if out > P.LeaveTimeout then return false, 'fail_left_vehicle' end
        if not exam.lastWarn or nowS - exam.lastWarn >= WARN_EVERY then
            exam.lastWarn = nowS
            TriggerClientEvent('pop_license:client:warn', src, 'warn_return', math.max(0, P.LeaveTimeout - out))
        end
    end

    local cooldown = P.FaultCooldown * 1000
    local point = exam.route[exam.index]

    -- Vitesse
    local speed = #GetEntityVelocity(veh) * SPEED_FACTOR
    if speed > point.limit + P.SpeedTolerance then
        exam.overSince = exam.overSince or now
        if now - exam.overSince > P.SpeedGrace * 1000 and now - exam.lastFault.speed >= cooldown then
            addFault(src, exam, 'speed', now)
            exam.overSince = now
        end
    else
        exam.overSince = nil
    end

    -- Dégâts (la première lecture fixe la référence)
    local body = GetVehicleBodyHealth(veh)
    if not inGrace and exam.lastBody and exam.lastBody - body >= P.DamageStep and now - exam.lastFault.damage >= cooldown then
        addFault(src, exam, 'damage', now)
    end
    exam.lastBody = body

    if exam.faults >= P.MaxFaults then return false, 'fail_faults' end

    -- Checkpoint
    if #(GetEntityCoords(veh) - point.coords) <= P.Radius + 2.0 then
        exam.index = exam.index + 1
        local nextPoint = exam.route[exam.index]
        if not nextPoint then return true, 'exam_passed' end
        TriggerClientEvent('pop_license:client:checkpoint', src, exam.index, #exam.route, xyz(nextPoint.coords), nextPoint.limit)
    end
    return nil
end

local function startLoop()
    if loopRunning then return end
    loopRunning = true
    CreateThread(function()
        while next(License.Exams) do
            local ended = {}
            for src, exam in pairs(License.Exams) do
                local ok, passed, reason = pcall(tick, src, exam)
                if not ok then
                    print(('[pop_license] exam loop error: %s'):format(tostring(passed)))
                elseif reason then
                    ended[#ended + 1] = { src, passed, reason }
                end
            end
            -- Fins traitées hors du parcours (Grant attend la base de données).
            for _, e in ipairs(ended) do License.EndExam(e[1], e[2], e[3]) end
            Wait(500)
        end
        loopRunning = false
    end)
end

Callback.Register('pop_license:startPractical', function(src, licType)
    if not License.IsType(licType) then return false, 'error' end
    local identifier, err, args = License.CheckSchool(src, licType)
    if not identifier then return false, err, args end
    if not License.IsValid(identifier, 'theory') then return false, 'need_theory' end
    if spawnBusy() then return false, 'spawn_busy' end
    if countExams() >= P.MaxConcurrent then return false, 'busy' end

    local def = Config.Licenses[licType]
    License.Busy[src] = licType -- réservé pendant la création (aucun double appel)
    local paid, account = License.Pay(src, def.price)
    if not paid then
        License.Busy[src] = nil
        return false, account
    end

    local s = Config.School.Spawn
    local ok, veh = pcall(CreateVehicleServerSetter, joaat(def.model), def.type or 'automobile', s.x, s.y, s.z, s.w)
    if ok and veh and veh ~= 0 then
        local timeout = GetGameTimer() + 3000
        while not DoesEntityExist(veh) and GetGameTimer() < timeout do Wait(50) end
    end
    if not ok or not veh or veh == 0 or not DoesEntityExist(veh) or not GetPlayerName(src) then
        if ok and veh and veh ~= 0 then deleteVehicle(veh) end
        License.Busy[src] = nil
        License.Refund(src, account, def.price)
        return false, 'error'
    end

    SetVehicleNumberPlateText(veh, P.Plate)
    Entity(veh).state:set('fuel', 100.0, true)
    SetEntityRoutingBucket(veh, GetPlayerRoutingBucket(src))

    local route = routeOf(licType)
    local netId = NetworkGetNetworkIdFromEntity(veh)
    License.Exams[src] = {
        licType = licType, identifier = identifier, veh = veh, netId = netId, route = route,
        index = 1, faults = 0, startedAt = os.time(), overSince = nil,
        lastFault = { speed = 0, damage = 0 }, lastBody = nil, outSince = nil,
    }
    startLoop()
    License.Debug('practical %s started for %s (%d checkpoints)', licType, src, #route)
    return true, {
        netId = netId, total = #route, first = xyz(route[1].coords), limit = route[1].limit,
        timeLimit = P.TimeLimit, maxFaults = P.MaxFaults,
    }
end)

Callback.Register('pop_license:abandon', function(src)
    if License.Exams[src] then License.EndExam(src, false, 'fail_abandon') end
    return true
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, exam in pairs(License.Exams) do deleteVehicle(exam.veh) end
end)

-- Relevé des parcours (Config.Debug seulement) : /pop_license_pos réservé aux admins.
if Config.Debug then
    Callback.Register('pop_license:debugPos', function(src)
        return Bridge.IsAdmin(src)
    end)
end
