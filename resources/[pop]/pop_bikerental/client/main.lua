-- pop_bikerental: client. Display vehicles (frozen, locked), "Rent" option, and spawn of the
-- rented vehicle. (Véhicules d'exposition, option de location et apparition du véhicule loué.)

local staticVehicles = {}
local targetIds = {}

local function notify(title, message, icon)
    Bridge.Notify({
        title = title,
        message = message,
        icon = icon,
        duration = Config.NotifyDuration
    })
end

-- Model loading with a time limit (no endless loop if the model does not exist).
local function loadModel(hash)
    if not IsModelInCdimage(hash) then return false end
    RequestModel(hash)
    local timeout = GetGameTimer() + Config.ModelTimeout
    while not HasModelLoaded(hash) do
        if GetGameTimer() > timeout then return false end
        Wait(10)
    end
    return true
end

-- Is the spawn point free? Display vehicles do not count.
local function isSpawnClear(coords, radius)
    local ignore = {}
    for _, v in ipairs(staticVehicles) do ignore[v] = true end
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        if not ignore[veh] and #(GetEntityCoords(veh) - coords) <= radius then
            return false
        end
    end
    return true
end

local function rent(model, spawn)
    local isClear = isSpawnClear(vector3(spawn.x, spawn.y, spawn.z), Config.SpawnClearRadius)
    if not isClear then
        notify(L('zone_blocked_title'), L('zone_blocked'), 'fas fa-triangle-exclamation')
        return
    end
    TriggerServerEvent('pop_bikerental:server:buyVehicle', model)
end

local function addRentOption(veh, data, spawn)
    local option = {
        name = 'rent_' .. data.model,
        icon = 'fas fa-key',
        label = L(data.label, Config.Price),
        distance = 2.5,
        onSelect = function() rent(data.model, spawn) end,
    }
    if GetResourceState('ox_target') == 'started' then
        -- ox_target direct: the 'rent_*' name is required by the onlyRentTarget filter of the
        -- server's ox_target (Bridge.Target uses its own names, the option would be hidden).
        exports.ox_target:addLocalEntity(veh, { option })
    else
        targetIds[#targetIds + 1] = Bridge.Target.AddLocalEntity(veh, { option })
    end
end

CreateThread(function()
    while not Bridge.IsLoaded() do
        Wait(500)
    end

    for _, location in ipairs(Config.Locations) do
        local spawn = location.spawnCoords
        for _, data in ipairs(location.displayVehicles) do
            local hash = GetHashKey(data.model)
            if not loadModel(hash) then
                if Config.Debug then
                    print(('^3[pop_bikerental] model not found: %s (display vehicle skipped)^7'):format(data.model))
                end
                goto continue
            end

            local veh = CreateVehicle(hash, data.coords.x, data.coords.y, data.coords.z - Config.DisplayZOffset, data.coords.w, false, false)
            SetEntityAsMissionEntity(veh, true, true)
            SetEntityInvincible(veh, true)
            FreezeEntityPosition(veh, true)
            SetVehicleDoorsLocked(veh, 2)
            SetModelAsNoLongerNeeded(hash)

            -- Only the "Rent ..." option on these display vehicles.
            Entity(veh).state:set('onlyRentTarget', true, false)

            staticVehicles[#staticVehicles + 1] = veh
            addRentOption(veh, data, spawn)
            ::continue::
        end
    end
end)

RegisterNetEvent('pop_bikerental:client:spawnVehicle', function(model, sx, sy, sz, sw)
    local hash = GetHashKey(model)
    if not loadModel(hash) then return end

    local vehicle = CreateVehicle(hash, sx, sy, sz, sw, true, false)
    if vehicle == 0 then return end
    SetVehicleOnGroundProperly(vehicle)
    SetVehicleHasBeenOwnedByPlayer(vehicle, true)
    SetEntityAsMissionEntity(vehicle, true, true)
    TaskWarpPedIntoVehicle(PlayerPedId(), vehicle, -1)
    SetModelAsNoLongerNeeded(hash)
    local plate = GetVehicleNumberPlateText(vehicle)

    -- vehicle_keys is optional: only if it runs on the server.
    if model == Config.KeysModel and GetResourceState('vehicle_keys') == 'started' then
        pcall(TriggerServerEvent, 'vehicle_keys:server:giveKey', plate, L('keys_label'))
        notify(L('keys_title'), L('keys_received'), 'fas fa-key')
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    for _, id in ipairs(targetIds) do pcall(Bridge.Target.Remove, id) end
    for _, veh in ipairs(staticVehicles) do
        if DoesEntityExist(veh) then
            DeleteEntity(veh)
        end
    end
end)
