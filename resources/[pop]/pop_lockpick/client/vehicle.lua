-- POP Lockpick : véhicules (option de ciblage) et démarrage à chaud (touche).
-- Aucune boucle au repos : ciblage par le bridge, entrée dans un véhicule par gameEventTriggered,
-- surveillance du moteur (500 ms) seulement au volant d'un véhicule crocheté.

local function isLocked(veh)
    local status = GetVehicleDoorLockStatus(veh)
    return (status ~= 0 and status ~= 1) or GetVehicleDoorsLockedForPlayer(veh, PlayerId())
end

local function hasItem(item)
    if not item then return true end
    return Bridge.HasItem(item) ~= false -- nil (pop_inventory) : le serveur vérifiera
end

------------------------------------------------------------------------
-- Crochetage (ALT + clic avec ox_target)
------------------------------------------------------------------------

local function canLockpick(veh)
    if Lockpick.busy or not veh or veh == 0 or not DoesEntityExist(veh) then return false end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) then return false end
    if not Config.Vehicle.Classes[GetVehicleClass(veh)] then return false end
    if Config.Vehicle.OnlyLocked and not isLocked(veh) then return false end
    return hasItem(Config.Item)
end

local function lockpickVehicle(veh)
    CreateThread(function()
        if not DoesEntityExist(veh) or not NetworkGetEntityIsNetworked(veh) then
            return Bridge.Notify(L('not_lockpickable'), 'error')
        end
        TaskTurnPedToFaceEntity(PlayerPedId(), veh, 800)
        Wait(800)
        Lockpick.Run('vehicle', VehToNet(veh), GetVehicleClass(veh), function()
            if DoesEntityExist(veh) then
                SetVehicleDoorsLocked(veh, 1)
                SetVehicleDoorsLockedForPlayer(veh, PlayerId(), false)
            end
        end)
    end)
end

if Config.Vehicle.Enabled then
    CreateThread(function()
        -- Le bridge n'a pas d'option « tous les véhicules » : on cible tous les modèles connus du jeu.
        Bridge.Target.AddModel(GetAllVehicleModels(), {
            {
                label = L('target_vehicle'),
                icon = 'fa-solid fa-unlock-keyhole',
                distance = Config.Vehicle.Distance,
                canInteract = canLockpick,
                onSelect = lockpickVehicle,
            },
        })
    end)
end

------------------------------------------------------------------------
-- Démarrage à chaud
------------------------------------------------------------------------

if not Config.Hotwire.Enabled then return end

local watching = nil -- véhicule dont le moteur est surveillé (voir watchEngine)
local KEYS_CONFIGURED = type(Config.KeysExport) == 'table' and (Config.KeysExport.resource or '') ~= ''

local function driverVehicle()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return nil end
    return veh
end

local function hasKeys(veh)
    local ok, res = pcall(Config.HasKeys, veh)
    return ok and res == true
end

local function isStolen(veh)
    return Entity(veh).state.popLockpickStolen == true
end

local function hotwire()
    local veh = driverVehicle()
    if not veh or Lockpick.busy then return end
    -- Touche Y par défaut (modifiable par chaque joueur) : rien à faire si le moteur tourne ou si on a les clés.
    if GetIsVehicleEngineRunning(veh) or hasKeys(veh) then return end
    if not NetworkGetEntityIsNetworked(veh) then return end
    local class = GetVehicleClass(veh)
    if Config.Hotwire.Classes[class] == false then return Bridge.Notify(L('not_lockpickable'), 'error') end
    if not hasItem(Config.Hotwire.Item or nil) then
        return Bridge.Notify(L('missing_item', Config.Hotwire.Item), 'error')
    end
    CreateThread(function()
        Lockpick.Run('hotwire', VehToNet(veh), class, function()
            if not DoesEntityExist(veh) then return end
            watching = nil -- le statebag « démarré à chaud » peut arriver juste après
            SetVehicleNeedsToBeHotwired(veh, false)
            SetVehicleEngineOn(veh, true, false, true)
            Config.OnHotwired(veh)
        end)
    end)
end

RegisterCommand('pop_lockpick_hotwire', hotwire, false)
RegisterKeyMapping('pop_lockpick_hotwire', L('key_hotwire'), 'keyboard', Config.Hotwire.Key)

-- Moteur coupé tant qu'un véhicule crocheté n'est pas démarré à chaud (seulement au volant).

local function watchEngine(veh)
    if watching == veh then return end
    watching = veh
    SetVehicleEngineOn(veh, false, true, true)
    CreateThread(function()
        while watching == veh do
            if not DoesEntityExist(veh) or GetPedInVehicleSeat(veh, -1) ~= PlayerPedId() then break end
            if not isStolen(veh) or hasKeys(veh) then break end
            if GetIsVehicleEngineRunning(veh) and not Lockpick.busy then SetVehicleEngineOn(veh, false, true, true) end
            Wait(500)
        end
        if watching == veh then watching = nil end
    end)
end

local function onEnterDriver(veh)
    Wait(1000) -- état du moteur stable après l'entrée
    if driverVehicle() ~= veh or hasKeys(veh) then return end
    local stolen = isStolen(veh)
    if stolen and Config.Hotwire.BlockStolenEngine then watchEngine(veh) end
    if Config.Hotwire.Hint and (stolen or KEYS_CONFIGURED) and Config.Hotwire.Classes[GetVehicleClass(veh)] ~= false then
        Bridge.Notify(L('hotwire_hint', Config.Hotwire.Key), 'info')
    end
end

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkPlayerEnteredVehicle' or args[1] ~= PlayerId() then return end
    local veh = args[2]
    if veh and veh ~= 0 then
        CreateThread(function()
            if driverVehicle() == veh then onEnterDriver(veh) end
        end)
    end
end)

-- (Re)démarrage de la ressource alors que le joueur est déjà au volant.
CreateThread(function()
    local veh = driverVehicle()
    if veh then onEnterDriver(veh) end
end)
