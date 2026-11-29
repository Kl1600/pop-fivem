-- pop_impound, client : propriétés d'un véhicule, label du modèle, callback modelInfo,
-- finalisation d'une sortie de fourrière et blip temporaire du véhicule rendu.

Vehicle = {}

local BLIP_TIME = 120000 -- ms, durée max du blip temporaire
local tempBlip = nil     -- { blip, veh }

------------------------------------------------------------------------
-- Utilitaires
------------------------------------------------------------------------

--- Hash signé 32 bits (les modèles arrivent du serveur en non signé).
function Vehicle.Hash(model)
    model = math.tointeger(tonumber(model)) or 0
    model = model & 0xFFFFFFFF
    if model > 0x7FFFFFFF then model = model - 0x100000000 end
    return model
end

--- Nom du véhicule venant du jeu (jamais en locale).
function Vehicle.Label(model)
    local name = GetDisplayNameFromVehicleModel(Vehicle.Hash(model))
    local label = GetLabelText(name)
    if label == nil or label == 'NULL' or label == '' then return name end
    return label
end

local function waitFor(check, timeout)
    local limit = GetGameTimer() + timeout
    while not check() do
        if GetGameTimer() >= limit then return false end
        Wait(50)
    end
    return true
end

--- Demande le contrôle réseau d'une entité (timeout en ms). Renvoie true si obtenu.
function Vehicle.RequestControl(entity, timeout)
    if not DoesEntityExist(entity) then return false end
    if NetworkHasControlOfEntity(entity) then return true end
    NetworkRequestControlOfEntity(entity)
    return waitFor(function()
        if not DoesEntityExist(entity) then return true end
        if NetworkHasControlOfEntity(entity) then return true end
        NetworkRequestControlOfEntity(entity)
        return false
    end, timeout or 2000) and NetworkHasControlOfEntity(entity)
end

------------------------------------------------------------------------
-- Callback serveur -> client : validité du modèle avant la sortie
------------------------------------------------------------------------

local CLASS_TYPES = { [8] = 'bike', [13] = 'bike', [14] = 'boat', [15] = 'heli', [16] = 'plane' }

Callback.Register('pop_impound:modelInfo', function(model)
    local hash = Vehicle.Hash(model)
    local valid = IsModelInCdimage(hash) and IsModelAVehicle(hash) and not IsThisModelATrain(hash)
    if not valid then return false, 'automobile' end
    return true, CLASS_TYPES[GetVehicleClassFromName(hash)] or 'automobile'
end)

------------------------------------------------------------------------
-- Propriétés (format pop_vehiclepersistence, mêmes clés que les props ESX / QB)
------------------------------------------------------------------------

local MODS = {
    modSpoilers = 0, modFrontBumper = 1, modRearBumper = 2, modSideSkirt = 3, modExhaust = 4,
    modFrame = 5, modGrille = 6, modHood = 7, modFender = 8, modRightFender = 9, modRoof = 10,
    modEngine = 11, modBrakes = 12, modTransmission = 13, modHorns = 14, modSuspension = 15,
    modArmor = 16, modPlateHolder = 25, modVanityPlate = 26, modTrimA = 27, modOrnaments = 28,
    modDashboard = 29, modDial = 30, modDoorSpeaker = 31, modSeats = 32, modSteeringWheel = 33,
    modShifterLeavers = 34, modAPlate = 35, modSpeakers = 36, modTrunk = 37, modHydrolic = 38,
    modEngineBlock = 39, modAirFilter = 40, modStruts = 41, modArchCover = 42, modAerials = 43,
    modTrimB = 44, modTank = 45, modWindows = 46,
}
local TOGGLES = { modTurbo = 18, modSmokeEnabled = 20, modXenon = 22 }

-- Élément i d'une liste, qu'elle vienne d'un tableau ou d'un objet JSON ("1", "2", ...).
local function at(t, i)
    if type(t) ~= 'table' then return nil end
    local v = t[i]
    if v == nil then v = t[tostring(i)] end
    return v
end

local function isOn(v)
    return v == true or v == 1
end

local function num(v)
    v = tonumber(v)
    return v and v + 0.0 or nil
end

local function int(v)
    v = tonumber(v)
    return v and math.floor(v) or nil
end

local function applyColours(veh, props)
    local c1, c2 = GetVehicleColours(veh)
    local pearl, wheel = GetVehicleExtraColours(veh)
    if type(props.color1) == 'table' then
        SetVehicleCustomPrimaryColour(veh, int(at(props.color1, 1)) or 0, int(at(props.color1, 2)) or 0, int(at(props.color1, 3)) or 0)
    elseif props.color1 then
        c1 = int(props.color1) or c1
    end
    if type(props.color2) == 'table' then
        SetVehicleCustomSecondaryColour(veh, int(at(props.color2, 1)) or 0, int(at(props.color2, 2)) or 0, int(at(props.color2, 3)) or 0)
    elseif props.color2 then
        c2 = int(props.color2) or c2
    end
    SetVehicleColours(veh, c1, c2)
    SetVehicleExtraColours(veh, int(props.pearlescentColor) or pearl, int(props.wheelColor) or wheel)
end

local function applyNeons(veh, props)
    if type(props.neonEnabled) == 'table' then
        for i = 1, 4 do SetVehicleNeonLightEnabled(veh, i - 1, isOn(at(props.neonEnabled, i))) end
    end
    if type(props.neonColor) == 'table' and at(props.neonColor, 1) then
        SetVehicleNeonLightsColour(veh, int(at(props.neonColor, 1)) or 255, int(at(props.neonColor, 2)) or 255, int(at(props.neonColor, 3)) or 255)
    end
    if type(props.tyreSmokeColor) == 'table' and at(props.tyreSmokeColor, 1) then
        SetVehicleTyreSmokeColor(veh, int(at(props.tyreSmokeColor, 1)) or 255, int(at(props.tyreSmokeColor, 2)) or 255, int(at(props.tyreSmokeColor, 3)) or 255)
    end
end

local function applyMods(veh, props)
    if props.wheels then SetVehicleWheelType(veh, int(props.wheels) or 0) end
    for key, index in pairs(MODS) do
        local v = int(props[key])
        if v then SetVehicleMod(veh, index, v, false) end
    end
    if props.modFrontWheels then SetVehicleMod(veh, 23, int(props.modFrontWheels) or -1, isOn(props.modCustomFrontWheels)) end
    if props.modBackWheels then SetVehicleMod(veh, 24, int(props.modBackWheels) or -1, isOn(props.modCustomBackWheels)) end
    for key, index in pairs(TOGGLES) do
        if props[key] ~= nil then ToggleVehicleMod(veh, index, isOn(props[key])) end
    end
    if props.xenonColor then SetVehicleXenonLightsColor(veh, int(props.xenonColor) or 255) end
    if props.windowTint then SetVehicleWindowTint(veh, int(props.windowTint) or 0) end
    if props.modLivery and int(props.modLivery) ~= -1 then SetVehicleMod(veh, 48, int(props.modLivery) or 0, false) end
    if props.livery then SetVehicleLivery(veh, int(props.livery) or 0) end
    if type(props.extras) == 'table' then
        for id, enabled in pairs(props.extras) do
            local extra = tonumber(id)
            if extra and DoesExtraExist(veh, extra) then SetVehicleExtra(veh, extra, isOn(enabled) and 0 or 1) end
        end
    end
end

local function applyDamage(veh, props)
    if props.bodyHealth then SetVehicleBodyHealth(veh, num(props.bodyHealth) or 1000.0) end
    if props.engineHealth then SetVehicleEngineHealth(veh, num(props.engineHealth) or 1000.0) end
    if props.tankHealth then SetVehiclePetrolTankHealth(veh, num(props.tankHealth) or 1000.0) end
    if props.health then SetEntityHealth(veh, int(props.health) or 1000) end
    if type(props.tyres) == 'table' then
        for id, burst in pairs(props.tyres) do
            local tyre = tonumber(id)
            if tyre and burst then SetVehicleTyreBurst(veh, tyre, true, 1000.0) end
        end
    end
    if type(props.doorsBroken) == 'table' then
        for id, broken in pairs(props.doorsBroken) do
            local door = tonumber(id)
            if door and broken then SetVehicleDoorBroken(veh, door, true) end
        end
    end
    if type(props.windowsBroken) == 'table' then
        for id, broken in pairs(props.windowsBroken) do
            local window = tonumber(id)
            if window and broken then SmashVehicleWindow(veh, window) end
        end
    end
end

local function applyFuel(veh, props)
    local fuel = num(props.fuelLevel) or num(props.fuel)
    if not fuel then return end
    SetVehicleFuelLevel(veh, fuel)
    if DecorIsRegisteredAsType('fFuel', 1) then DecorSetFloat(veh, 'fFuel', fuel) end
end

--- Applique des propriétés (pop_vehiclepersistence / ESX / QB) sur un véhicule.
function Vehicle.SetProps(veh, props)
    if not DoesEntityExist(veh) or type(props) ~= 'table' then return end
    SetVehicleModKit(veh, 0)
    if props.plate then SetVehicleNumberPlateText(veh, tostring(props.plate)) end
    if props.plateIndex then SetVehicleNumberPlateTextIndex(veh, int(props.plateIndex) or 0) end
    applyColours(veh, props)
    applyMods(veh, props)
    applyNeons(veh, props)
    applyDamage(veh, props)
    applyFuel(veh, props)
    if props.dirtLevel then SetVehicleDirtLevel(veh, num(props.dirtLevel) or 0.0) end
end

------------------------------------------------------------------------
-- Blip temporaire du véhicule rendu
------------------------------------------------------------------------

local function removeBlip()
    if tempBlip and DoesBlipExist(tempBlip.blip) then RemoveBlip(tempBlip.blip) end
    tempBlip = nil
end

function Vehicle.AddBlip(veh)
    removeBlip()
    if not DoesEntityExist(veh) then return end
    local blip = AddBlipForEntity(veh)
    SetBlipSprite(blip, 225)
    SetBlipColour(blip, 3)
    SetBlipScale(blip, 0.85)
    SetBlipFlashes(blip, true)
    SetBlipFlashTimer(blip, 4000)
    AddTextEntry('POP_IMPOUND_VEHICLE', L('blip_vehicle'))
    BeginTextCommandSetBlipName('POP_IMPOUND_VEHICLE')
    EndTextCommandSetBlipName(blip)

    local entry = { blip = blip, veh = veh }
    tempBlip = entry
    CreateThread(function()
        local limit = GetGameTimer() + BLIP_TIME
        while tempBlip == entry do
            Wait(1000)
            if tempBlip ~= entry then break end
            if GetGameTimer() >= limit or not DoesEntityExist(veh)
                or GetVehiclePedIsIn(PlayerPedId(), false) == veh then
                removeBlip()
            end
        end
    end)
end

------------------------------------------------------------------------
-- Finalisation d'une sortie (réponse de pop_impound:release)
------------------------------------------------------------------------

--- data = { netId, plate, props, price, method, spot }. Renvoie l'entité ou nil.
function Vehicle.FinishRelease(data)
    local netId = tonumber(data and data.netId)
    if not netId then return nil end
    if not waitFor(function() return NetworkDoesNetworkIdExist(netId) end, 5000) then return nil end
    local veh = NetToVeh(netId)
    if not waitFor(function()
        veh = NetToVeh(netId)
        return veh ~= 0 and DoesEntityExist(veh)
    end, 2000) then return nil end

    Vehicle.RequestControl(veh, 2000)
    Vehicle.SetProps(veh, data.props)
    if type(data.plate) == 'string' then SetVehicleNumberPlateText(veh, data.plate) end
    Vehicle.AddBlip(veh)
    return veh
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removeBlip()
end)
