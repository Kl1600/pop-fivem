-- pop_logs : signale au serveur la mort du joueur local (event natif, aucune boucle au repos).
-- La boucle Wait(1000) ne tourne que tant que le joueur est mort, pour savoir quand il revit.

local reported = false
local watching = false

local function isDead(ped)
    return IsPedDeadOrDying(ped, true) or IsEntityDead(ped)
end

local function watchRevive()
    if watching then return end
    watching = true
    CreateThread(function()
        repeat Wait(1000) until not isDead(PlayerPedId())
        reported = false
        watching = false
    end)
end

-- Joueur qui a infligé le coup (conducteur si c'est un véhicule), ou nil.
local function killerServerId(attacker, victim)
    if type(attacker) ~= 'number' or attacker == 0 or not DoesEntityExist(attacker) then return nil end
    if IsEntityAVehicle(attacker) then
        attacker = GetPedInVehicleSeat(attacker, -1)
        if not attacker or attacker == 0 then return nil end
    end
    if attacker == victim or not IsEntityAPed(attacker) or not IsPedAPlayer(attacker) then return nil end
    local player = NetworkGetPlayerIndexFromPed(attacker)
    if not player or player == -1 or player == PlayerId() then return nil end
    local id = GetPlayerServerId(player)
    return id and id > 0 and id or nil
end

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' or reported or not Config.Auto.death then return end
    local ped = PlayerPedId()
    if args[1] ~= ped or not isDead(ped) then return end
    reported = true
    local weapon = type(args[7]) == 'number' and math.tointeger(args[7]) or nil
    TriggerServerEvent('pop_logs:server:death', killerServerId(args[2], ped), weapon)
    watchRevive()
end)
