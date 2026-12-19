-- POP Garage, client : points des garages, menu, sortie et rangement des véhicules.
-- Au repos : une vérification par seconde de la distance au garage le plus proche, rien d'autre.

local open = nil        -- garage ouvert dans la NUI
local nearGarage = nil  -- garage dont on est dans la zone (en conduisant)
local describe, store   -- définies plus bas

-- Propriétés du véhicule : fonctions du framework si présentes, sinon lecture / écriture minimales.
local ESX, QBCore
if Bridge.Framework == 'esx' then
    local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
    ESX = ok and obj or nil
elseif Bridge.Framework == 'qbcore' then
    QBCore = exports['qb-core']:GetCoreObject()
end

local function getProps(veh)
    if ESX then return ESX.Game.GetVehicleProperties(veh) end
    if QBCore then return QBCore.Functions.GetVehicleProperties(veh) end
    local c1, c2 = GetVehicleColours(veh)
    return { model = GetEntityModel(veh), plate = GetVehicleNumberPlateText(veh), color1 = c1, color2 = c2,
        fuelLevel = GetVehicleFuelLevel(veh), engineHealth = GetVehicleEngineHealth(veh), bodyHealth = GetVehicleBodyHealth(veh),
        dirtLevel = GetVehicleDirtLevel(veh) }
end

local function setProps(veh, p)
    if ESX then return ESX.Game.SetVehicleProperties(veh, p) end
    if QBCore then return QBCore.Functions.SetVehicleProperties(veh, p) end
    if p.plate then SetVehicleNumberPlateText(veh, tostring(p.plate)) end
    if p.color1 and p.color2 and type(p.color1) == 'number' then SetVehicleColours(veh, p.color1, p.color2) end
    if p.fuelLevel then SetVehicleFuelLevel(veh, p.fuelLevel + 0.0) end
    if p.engineHealth then SetVehicleEngineHealth(veh, p.engineHealth + 0.0) end
    if p.bodyHealth then SetVehicleBodyHealth(veh, p.bodyHealth + 0.0) end
    if p.dirtLevel then SetVehicleDirtLevel(veh, p.dirtLevel + 0.0) end
end

local function modelHash(m)
    if type(m) == 'string' then return tonumber(m) or joaat(m) end
    m = math.tointeger(tonumber(m)) or 0
    m = m & 0xFFFFFFFF
    if m > 0x7FFFFFFF then m = m - 0x100000000 end
    return m
end

local function label(m)
    local name = GetDisplayNameFromVehicleModel(modelHash(m))
    local text = GetLabelText(name)
    return (text and text ~= 'NULL' and text ~= '') and text or name
end

-- Fiche affichée par le garage : marque, nom, silhouette, caractéristiques du modèle (natives du jeu).
local KIND = { [8] = 'bike', [13] = 'bike', [2] = 'suv', [9] = 'suv', [6] = 'coupe', [7] = 'coupe', [4] = 'coupe' }
describe = function(v)
    local hash = modelHash(v.model)
    v.label = label(hash)
    local make = GetMakeNameFromVehicleModel(hash)
    local makeText = make and make ~= '' and GetLabelText(make) or ''
    v.brand = (makeText ~= 'NULL' and makeText) or make or ''
    v.model = type(v.model) == 'string' and v.model:lower() or GetDisplayNameFromVehicleModel(hash):lower()
    v.kind = KIND[GetVehicleClassFromName(hash)] or 'sedan'
    v.speed = GetVehicleModelEstimatedMaxSpeed(hash) * 3.6
    v.accel = GetVehicleModelAcceleration(hash)
    v.brake = GetVehicleModelMaxBraking(hash)
    v.seats = GetVehicleModelNumberOfSeats(hash)
end

local function freeSpot(g)
    for _, s in ipairs(g.spawns) do
        if not IsAnyVehicleNearPoint(s.x, s.y, s.z, 2.5) then return s end
    end
end

local function closeMenu()
    if not open then return end
    open = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function openMenu(g)
    if open then return end
    local ok, list, fee = Callback.Await('pop_garage:list', g.id)
    if not ok then return Bridge.Notify(L(list or 'error'), 'error') end
    for _, v in ipairs(list) do describe(v) end
    open = g
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    local canStore = veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped
    SendNUIMessage({ action = 'open', data = { garage = g.label, list = list, fee = fee, canStore = canStore, locale = GetLocaleTable(),
        rtl = Locales[Config.Locale] and Locales[Config.Locale]._rtl == true } })
    SetNuiFocus(true, true)
end

local function spawn(g, props, model)
    local spot = freeSpot(g)
    if not spot then return Bridge.Notify(L('no_spot'), 'error') end
    local hash = modelHash(model or props.model)
    if not IsModelInCdimage(hash) then return Bridge.Notify(L('error'), 'error') end
    RequestModel(hash)
    local t = GetGameTimer() + 8000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(50) end
    if not HasModelLoaded(hash) then return Bridge.Notify(L('error'), 'error') end
    local veh = CreateVehicle(hash, spot.x, spot.y, spot.z, spot.w, true, false)
    SetModelAsNoLongerNeeded(hash)
    SetVehicleOnGroundProperly(veh)
    SetEntityAsMissionEntity(veh, true, true)
    setProps(veh, props)
    SetVehicleEngineOn(veh, false, true, true)
    if Config.KeysEvent ~= '' then TriggerEvent(Config.KeysEvent, GetVehicleNumberPlateText(veh)) end
    Bridge.Notify(L('taken', label(hash)), 'success')
end

RegisterNUICallback('take', function(data, cb)
    cb('ok')
    local g = open
    if not g then return end
    closeMenu()
    CreateThread(function()
        local ok, props, model, fee = Callback.Await('pop_garage:take', g.id, data and data.plate)
        if not ok then return Bridge.Notify(L(props or 'error'), 'error') end
        if fee then Bridge.Notify(L('fee_paid', fee), 'success') end
        spawn(g, props, model)
    end)
end)
RegisterNUICallback('close', function(_, cb) cb('ok') closeMenu() end)
RegisterNUICallback('store', function(_, cb)
    cb('ok')
    local g = open
    closeMenu()
    if g then CreateThread(function() store(g) end) end
end)

store = function(g)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return end
    local props = getProps(veh)
    SetVehicleEngineOn(veh, false, true, true)
    local ok, reason = Callback.Await('pop_garage:store', g.id, NetworkGetNetworkIdFromEntity(veh), props)
    Bridge.Notify(L(ok and 'stored' or (reason or 'error')), ok and 'success' or 'error')
end

-- Points, blips, et détection légère de la zone de rangement.
CreateThread(function()
    while not Bridge.IsLoaded() do Wait(500) end
    for _, g in ipairs(Config.Garages) do
        if Config.Blip then
            local b = AddBlipForCoord(g.point.x, g.point.y, g.point.z)
            SetBlipSprite(b, Config.Blip.sprite); SetBlipColour(b, Config.Blip.color); SetBlipScale(b, Config.Blip.scale)
            SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING'); AddTextComponentSubstringPlayerName(g.label); EndTextCommandSetBlipName(b)
        end
        Bridge.Target.AddBoxZone('pop_garage_' .. g.id, g.point, vec3(1.6, 1.6, 2.4), 0.0, {
            { label = L('open_garage'), icon = 'fa-solid fa-warehouse', distance = 2.5, onSelect = function() openMenu(g) end },
        })
    end
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        nearGarage = nil
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
            local pos = GetEntityCoords(ped)
            for _, g in ipairs(Config.Garages) do
                if #(pos - g.point) < (g.radius or 25.0) then nearGarage = g break end
            end
        end
        Wait(nearGarage and 0 or 1000)
        if nearGarage then
            BeginTextCommandDisplayHelp('STRING')
            AddTextComponentSubstringPlayerName(('~INPUT_CONTEXT~ %s'):format(L('store_hint')))
            EndTextCommandDisplayHelp(0, false, false, -1)
            if IsControlJustReleased(0, Config.StoreKey.control) then store(nearGarage) end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and open then SetNuiFocus(false, false) end
end)
