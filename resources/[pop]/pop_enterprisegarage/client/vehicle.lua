-- pop_enterprisegarage, client : apparition, propriétés et suppression d'un véhicule.
-- Natives FiveM seulement (marche sur ESX, QBCore, Qbox et standalone).
-- Les propriétés gardent les noms du format ESX / QBCore (modEngine, color1...),
-- pour relire les véhicules déjà rangés avec l'ancienne version.

GarageVehicle = {}

local MODS = {
    modSpoilers = 0, modFrontBumper = 1, modRearBumper = 2, modSideSkirt = 3, modExhaust = 4,
    modFrame = 5, modGrille = 6, modHood = 7, modFender = 8, modRightFender = 9, modRoof = 10,
    modEngine = 11, modBrakes = 12, modTransmission = 13, modHorns = 14, modSuspension = 15,
    modArmor = 16, modFrontWheels = 23, modBackWheels = 24, modPlateHolder = 25,
    modVanityPlate = 26, modTrimA = 27, modOrnaments = 28, modDashboard = 29, modDial = 30,
    modDoorSpeaker = 31, modSeats = 32, modSteeringWheel = 33, modShifterLeavers = 34,
    modAPlate = 35, modSpeakers = 36, modTrunk = 37, modHydrolic = 38, modEngineBlock = 39,
    modAirFilter = 40, modStruts = 41, modArchCover = 42, modAerials = 43, modTrimB = 44,
    modTank = 45, modWindows = 46, modLivery = 48,
}
local TOGGLES = { modTurbo = 18, modSmokeEnabled = 20, modXenon = 22 }

local function round(n, d)
    local m = 10 ^ (d or 1)
    return math.floor((n or 0) * m + 0.5) / m
end

--- Charge un modèle (5 s au plus). Renvoie le hash ou nil.
local function loadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return nil end
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(10) end
    return HasModelLoaded(hash) and hash or nil
end

--- Lit les propriétés utiles du véhicule.
function GarageVehicle.GetProps(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    local color1, color2 = GetVehicleColours(veh)
    local pearl, wheelColor = GetVehicleExtraColours(veh)
    local props = {
        model = GetEntityModel(veh),
        plate = GetVehicleNumberPlateText(veh),
        plateIndex = GetVehicleNumberPlateTextIndex(veh),
        bodyHealth = round(GetVehicleBodyHealth(veh)),
        engineHealth = round(GetVehicleEngineHealth(veh)),
        tankHealth = round(GetVehiclePetrolTankHealth(veh)),
        fuelLevel = round(GetVehicleFuelLevel(veh)),
        dirtLevel = round(GetVehicleDirtLevel(veh)),
        color1 = color1, color2 = color2,
        pearlescentColor = pearl, wheelColor = wheelColor,
        wheels = GetVehicleWheelType(veh),
        windowTint = GetVehicleWindowTint(veh),
        xenonColor = GetVehicleXenonLightsColour(veh),
        livery = GetVehicleLivery(veh),
        neonEnabled = {
            IsVehicleNeonLightEnabled(veh, 0), IsVehicleNeonLightEnabled(veh, 1),
            IsVehicleNeonLightEnabled(veh, 2), IsVehicleNeonLightEnabled(veh, 3),
        },
        neonColor = table.pack(GetVehicleNeonLightsColour(veh)),
        tyreSmokeColor = table.pack(GetVehicleTyreSmokeColor(veh)),
        extras = {},
    }
    props.neonColor.n, props.tyreSmokeColor.n = nil, nil
    for id = 0, 20 do
        if DoesExtraExist(veh, id) then
            props.extras[tostring(id)] = IsVehicleExtraTurnedOn(veh, id) == 1 or IsVehicleExtraTurnedOn(veh, id) == true
        end
    end
    for name, index in pairs(MODS) do props[name] = GetVehicleMod(veh, index) end
    for name, index in pairs(TOGGLES) do props[name] = IsToggleModOn(veh, index) == 1 or IsToggleModOn(veh, index) == true end
    return props
end

--- Applique des propriétés (format ESX / QBCore ou celui de GetProps).
function GarageVehicle.SetProps(veh, props)
    if type(props) ~= 'table' or not DoesEntityExist(veh) then return end
    SetVehicleModKit(veh, 0)
    if props.plateIndex then SetVehicleNumberPlateTextIndex(veh, props.plateIndex) end
    if props.bodyHealth then SetVehicleBodyHealth(veh, props.bodyHealth + 0.0) end
    if props.engineHealth then SetVehicleEngineHealth(veh, props.engineHealth + 0.0) end
    if props.tankHealth then SetVehiclePetrolTankHealth(veh, props.tankHealth + 0.0) end
    if props.fuelLevel then SetVehicleFuelLevel(veh, props.fuelLevel + 0.0) end
    if props.dirtLevel then SetVehicleDirtLevel(veh, props.dirtLevel + 0.0) end
    if props.color1 or props.color2 then
        local c1, c2 = GetVehicleColours(veh)
        SetVehicleColours(veh, tonumber(props.color1) or c1, tonumber(props.color2) or c2)
    end
    if props.pearlescentColor or props.wheelColor then
        local p, w = GetVehicleExtraColours(veh)
        SetVehicleExtraColours(veh, props.pearlescentColor or p, props.wheelColor or w)
    end
    if props.wheels then SetVehicleWheelType(veh, props.wheels) end
    if props.windowTint then SetVehicleWindowTint(veh, props.windowTint) end
    if type(props.neonEnabled) == 'table' then
        for i = 1, 4 do SetVehicleNeonLightEnabled(veh, i - 1, props.neonEnabled[i] == true) end
    end
    if type(props.neonColor) == 'table' and props.neonColor[1] then
        SetVehicleNeonLightsColour(veh, props.neonColor[1], props.neonColor[2], props.neonColor[3])
    end
    if type(props.tyreSmokeColor) == 'table' and props.tyreSmokeColor[1] then
        SetVehicleTyreSmokeColor(veh, props.tyreSmokeColor[1], props.tyreSmokeColor[2], props.tyreSmokeColor[3])
    end
    if type(props.extras) == 'table' then
        for id, on in pairs(props.extras) do
            local n = tonumber(id)
            if n and DoesExtraExist(veh, n) then SetVehicleExtra(veh, n, not (on == true or on == 1)) end
        end
    end
    for name, index in pairs(MODS) do
        if props[name] ~= nil then SetVehicleMod(veh, index, tonumber(props[name]) or -1, false) end
    end
    for name, index in pairs(TOGGLES) do
        if props[name] ~= nil then ToggleVehicleMod(veh, index, props[name] == true or props[name] == 1) end
    end
    if props.xenonColor then SetVehicleXenonLightsColor(veh, props.xenonColor) end
    if props.livery and props.livery >= 0 then SetVehicleLivery(veh, props.livery) end
end

--- Fait apparaître un véhicule réseau. Renvoie l'entité ou nil.
function GarageVehicle.Spawn(model, coords, heading)
    local hash = loadModel(model)
    if not hash then return nil end
    local veh = CreateVehicle(hash, coords.x, coords.y, coords.z, heading or 0.0, true, false)
    SetModelAsNoLongerNeeded(hash)
    if not veh or veh == 0 then return nil end
    local timeout = GetGameTimer() + 3000
    while not NetworkGetEntityIsNetworked(veh) and GetGameTimer() < timeout do Wait(10) end
    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleHasBeenOwnedByPlayer(veh, true)
    SetVehicleNeedsToBeHotwired(veh, false)
    SetVehRadioStation(veh, 'OFF')
    SetVehicleOnGroundProperly(veh)
    return veh
end

--- Supprime un véhicule (prend le contrôle réseau d'abord, 1 s au plus).
function GarageVehicle.Delete(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    NetworkRequestControlOfEntity(veh)
    local timeout = GetGameTimer() + 1000
    while not NetworkHasControlOfEntity(veh) and GetGameTimer() < timeout do
        Wait(10)
        NetworkRequestControlOfEntity(veh)
    end
    SetEntityAsMissionEntity(veh, true, true)
    DeleteVehicle(veh)
    if DoesEntityExist(veh) then DeleteEntity(veh) end
end
