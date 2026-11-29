-- pop_impound, client : lots (blip, PNJ du guichet, registre), avis et reçus (NUI).
-- Aucun focus NUI : la NUI affiche seulement, les choix passent par le menu d'interaction.

local Impound = {}

local PED_SPAWN = 60.0      -- m, création du PNJ
local PED_DESPAWN = 80.0    -- m, suppression du PNJ
local FAR = 300.0           -- m, au-delà : thread à 5000 ms
local PED_TIMEOUT = 3000    -- ms, chargement du modèle du PNJ
local REGISTRY_TIMEOUT = 30000
local PAY_DURATION = 2000

local blips = nil  -- [i] = blip
local peds = {}    -- [lotId] = ped
local registry = nil -- { lot, ped, key, vehicles }

------------------------------------------------------------------------
-- Utilitaires
------------------------------------------------------------------------

--- Source de véhicules active côté client (sinon ni blip ni PNJ).
function Impound.Enabled()
    return Config.VehicleSource ~= 'none' and (Config.VehicleSource ~= 'auto'
        or Bridge.Framework ~= 'standalone'
        or GetResourceState('pop_vehiclepersistence') == 'started')
end

function Impound.Money(n)
    return Config.Currency .. tostring(math.floor(tonumber(n) or 0))
end

local function notifyError(err)
    Bridge.Notify(L(err or 'error'), 'error')
end

local function lotLabel(lot)
    return lot.label or L('blip_name')
end

local function officeKey(lot)
    return 'office_' .. lot.id
end

local function nui(data)
    SendNUIMessage(data)
end

-- Rue + zone, calculées par le jeu (jamais en locale).
local function locationOf(coords)
    local x, y, z = tonumber(coords.x), tonumber(coords.y), tonumber(coords.z)
    if not x or not y or not z then return '' end
    local streetHash = GetStreetNameAtCoord(x, y, z)
    local street = GetStreetNameFromHashKey(streetHash) or ''
    local zone = GetLabelText(GetNameOfZone(x, y, z)) or ''
    if zone == 'NULL' then zone = '' end
    if street ~= '' and zone ~= '' then return street .. ', ' .. zone end
    return street ~= '' and street or zone
end

------------------------------------------------------------------------
-- Registre (mode guichet)
------------------------------------------------------------------------

local function closeRegistry()
    if not registry then return end
    local key = registry.key
    registry = nil
    nui({ action = 'registry', show = false })
    Menu.Close(key)
end

local function watchRegistry(current)
    CreateThread(function()
        local maxDist = Config.UseDistance + 3.0
        while registry == current do
            Wait(500)
            if registry ~= current then break end
            local pos = GetEntityCoords(PlayerPedId())
            if #(pos - current.lot.ped.coords.xyz) > maxDist or not DoesEntityExist(current.ped) then
                closeRegistry()
            end
        end
    end)
end

-- Le PNJ tend la main pendant le paiement (chargé au moment du geste).
local function counterAnim(ped)
    if not DoesEntityExist(ped) then return end
    RequestAnimDict('mp_common')
    local limit = GetGameTimer() + 1000
    while not HasAnimDictLoaded('mp_common') and GetGameTimer() < limit do Wait(10) end
    if HasAnimDictLoaded('mp_common') then
        TaskPlayAnim(ped, 'mp_common', 'givetake1_b', 8.0, -8.0, PAY_DURATION, 48, 0.0, false, false, false)
    end
end

local function pay(current, v, method)
    if registry ~= current then return end
    counterAnim(current.ped)
    if not Gesture.Run('pay_' .. method, L('progress_paying'), PAY_DURATION, { face = current.ped }) then return end
    if registry ~= current then return end

    local ok, res = Callback.Await('pop_impound:release', current.lot.id, v.plate, method)
    closeRegistry()
    if not ok or type(res) ~= 'table' then return notifyError(res) end

    nui({
        action = 'ticket', kind = 'receipt', duration = Config.TicketDuration, currency = Config.Currency,
        sound = Config.SoundVolume, plate = res.plate or v.plate, label = v.label,
        price = tonumber(res.price) or 0, method = res.method or method, spot = tonumber(res.spot) or 1,
        time = GetCloudTimeAsInt(),
    })
    Vehicle.FinishRelease(res)
end

local function choose(current, v)
    if registry ~= current then return end
    nui({ action = 'registry', show = true, selected = v.plate })
    local dist = Config.UseDistance
    local options = {}
    if (tonumber(v.price) or 0) > 0 then
        local price = Impound.Money(v.price)
        options[#options + 1] = {
            label = L('pay_cash', price), icon = 'fas fa-money-bill', distance = dist,
            onSelect = Menu.Async(function() pay(current, v, 'cash') end),
        }
        options[#options + 1] = {
            label = L('pay_bank', price), icon = 'fas fa-credit-card', distance = dist,
            onSelect = Menu.Async(function() pay(current, v, 'bank') end),
        }
    else
        options[#options + 1] = {
            label = L('take_free'), icon = 'fas fa-money-bill', distance = dist,
            onSelect = Menu.Async(function() pay(current, v, 'cash') end),
        }
    end
    options[#options + 1] = Menu.CancelOption(current.key, dist)
    Menu.Sub(current.key, current.ped, options, REGISTRY_TIMEOUT, closeRegistry)
end

local function showVehicles(current)
    local dist = Config.UseDistance
    local options = {}
    for _, v in ipairs(current.vehicles) do
        local price = (tonumber(v.price) or 0) > 0 and Impound.Money(v.price) or L('free')
        options[#options + 1] = {
            label = L('option_vehicle', v.label, v.plate, price), icon = 'fas fa-car', distance = dist,
            onSelect = function() choose(current, v) end,
        }
    end
    options[#options + 1] = Menu.CancelOption(current.key, dist)
    Menu.Sub(current.key, current.ped, options, REGISTRY_TIMEOUT, closeRegistry)
end

local function openRegistry(lot, ped)
    if registry or Bridge.IsBusy() then return end
    local data, err = Callback.Await('pop_impound:getVehicles', lot.id)
    if type(data) ~= 'table' then return notifyError(err) end
    local list = type(data.vehicles) == 'table' and data.vehicles or {}
    if #list == 0 then return Bridge.Notify(L('no_vehicles'), 'info') end

    local vehicles, payload = {}, {}
    for _, v in ipairs(list) do
        if type(v) == 'table' and type(v.plate) == 'string' then
            local entry = {
                plate = v.plate, model = v.model, label = Vehicle.Label(v.model), status = v.status,
                reason = v.reason, days = v.days, price = tonumber(v.price) or 0,
            }
            vehicles[#vehicles + 1] = entry
            payload[#payload + 1] = {
                plate = entry.plate, label = entry.label, status = entry.status,
                reason = entry.reason, days = entry.days, price = entry.price,
            }
        end
    end
    if #vehicles == 0 then return Bridge.Notify(L('no_vehicles'), 'info') end

    local money = type(data.money) == 'table' and data.money or {}
    registry = { lot = lot, ped = ped, key = officeKey(lot), vehicles = vehicles }
    nui({
        action = 'registry', show = true, lot = lotLabel(lot), currency = Config.Currency, selected = nil,
        money = { cash = tonumber(money.cash) or 0, bank = tonumber(money.bank) or 0 },
        vehicles = payload,
    })
    showVehicles(registry)
    watchRegistry(registry)
end

------------------------------------------------------------------------
-- PNJ du guichet
------------------------------------------------------------------------

local function spawnPed(lot)
    local hash = joaat(lot.ped.model)
    if not IsModelInCdimage(hash) then return end
    RequestModel(hash)
    local limit = GetGameTimer() + PED_TIMEOUT
    while not HasModelLoaded(hash) do
        if GetGameTimer() >= limit then return end
        Wait(50)
    end
    local c = lot.ped.coords
    local ped = CreatePed(4, hash, c.x, c.y, c.z - 1.0, c.w, false, true)
    SetModelAsNoLongerNeeded(hash)
    if ped == 0 then return end

    SetEntityAsMissionEntity(ped, true, true)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    peds[lot.id] = ped

    Menu.Set(officeKey(lot), ped, {
        {
            label = L('action_retrieve'),
            icon = 'fas fa-warehouse',
            distance = Config.UseDistance,
            canInteract = function() return registry == nil and not Bridge.IsBusy() end,
            onSelect = Menu.Async(function(entity) openRegistry(lot, entity or ped) end),
        },
    })
end

local function deletePed(lot)
    local ped = peds[lot.id]
    peds[lot.id] = nil
    if registry and registry.lot == lot then closeRegistry() end
    Menu.Clear(officeKey(lot))
    if ped and DoesEntityExist(ped) then DeleteEntity(ped) end
end

------------------------------------------------------------------------
-- Blips
------------------------------------------------------------------------

local function createBlips()
    blips = {}
    for i, lot in ipairs(Config.Lots) do
        local c = lot.ped.coords
        local b = lot.blip or {}
        local blip = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(blip, b.sprite or 68)
        SetBlipColour(blip, b.color or 47)
        SetBlipScale(blip, b.scale or 0.8)
        SetBlipAsShortRange(blip, true)
        local entry = 'POP_IMPOUND_LOT_' .. i
        AddTextEntry(entry, lotLabel(lot))
        BeginTextCommandSetBlipName(entry)
        EndTextCommandSetBlipName(blip)
        blips[i] = blip
    end
end

local function removeBlips()
    for _, blip in pairs(blips or {}) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
    blips = nil
end

------------------------------------------------------------------------
-- Thread des lots : 1500 ms près d'un lot, 5000 ms au-delà de 300 m
------------------------------------------------------------------------

CreateThread(function()
    while true do
        local enabled = Impound.Enabled()
        local nearest = math.huge
        if enabled then
            if not blips then createBlips() end
            local pos = GetEntityCoords(PlayerPedId())
            for _, lot in ipairs(Config.Lots) do
                local d = #(pos - lot.ped.coords.xyz)
                if d < nearest then nearest = d end
                local ped = peds[lot.id]
                if ped and not DoesEntityExist(ped) then
                    deletePed(lot)
                    ped = nil
                end
                if d < PED_SPAWN and not ped then
                    spawnPed(lot)
                elseif d > PED_DESPAWN and ped then
                    deletePed(lot)
                end
            end
        else
            if blips then removeBlips() end
            for _, lot in ipairs(Config.Lots) do
                if peds[lot.id] then deletePed(lot) end
            end
        end
        Wait(nearest > FAR and 5000 or 1500)
    end
end)

------------------------------------------------------------------------
-- Avis de fourrière (propriétaire connecté)
------------------------------------------------------------------------

RegisterNetEvent('pop_impound:client:notice', function(data)
    if type(data) ~= 'table' then return end
    local coords = type(data.coords) == 'table' and data.coords or {}
    nui({
        action = 'ticket', kind = 'notice', duration = Config.TicketDuration, currency = Config.Currency,
        sound = Config.SoundVolume, plate = tostring(data.plate or ''), label = Vehicle.Label(data.model),
        reason = type(data.reason) == 'string' and data.reason or nil, location = locationOf(coords),
        price = tonumber(data.price) or 0, perDay = tonumber(data.perDay) or 0,
    })
end)

------------------------------------------------------------------------
-- Nettoyage
------------------------------------------------------------------------

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    registry = nil
    nui({ action = 'registry', show = false })
    removeBlips()
    for _, ped in pairs(peds) do
        if DoesEntityExist(ped) then DeleteEntity(ped) end
    end
    peds = {}
end)
