-- pop_ems : pharmacie des hôpitaux (en service). PNJ local créé à moins de 50 m et supprimé au-delà
-- de 60 m (thread Wait 2000 seulement en service), ou zone si Config.Pharmacy.ped == false.
-- NUI 'pharmacy' : le serveur vérifie tout (service, distance, prix, paiement, inventaire).

local KEYS = { 'bandage', 'kit', 'defib' }
local VALID_KEY = { bandage = true, kit = true, defib = true }
local SPAWN_DIST, DESPAWN_DIST = 50.0, 60.0

local peds = {}      -- [stationIndex] = { ped, target }
local zones = {}     -- ids des zones
local pedLoop = false
local openStation = nil

local function cfg()
    return type(Config.Pharmacy) == 'table' and Config.Pharmacy or nil
end

local function enabled()
    local c = cfg()
    return c ~= nil and c.enabled == true
end

local function payWith()
    if Bridge.Framework == 'standalone' then return 'free' end
    return cfg().payWith == 'player' and 'player' or 'society'
end

local function items()
    local prices = cfg().prices or {}
    local out = {}
    for _, key in ipairs(KEYS) do
        local price = tonumber(prices[key])
        if price and price >= 0 and Config.Items[key] ~= false then
            out[#out + 1] = { key = key, price = price }
        end
    end
    return out
end

local function maxAmount()
    return math.max(1, math.floor(tonumber(cfg().maxAmount) or 1))
end

------------------------------------------------------------------------
-- Panneau
------------------------------------------------------------------------

local function openPharmacy(stationIndex)
    local station = Config.Stations[stationIndex]
    if not Ems.onDuty or not station or not station.pharmacy then return end
    openStation = stationIndex
    Ems.OpenPanel('pharmacy', { payWith = payWith(), maxAmount = maxAmount(), items = items() })
    local p = station.pharmacy
    local center = vec3(p.x, p.y, p.z)
    local maxDist = Config.Distances.zone + 3.0
    Ems.WatchPanel('pharmacy', function()
        return Ems.onDuty and #(GetEntityCoords(PlayerPedId()) - center) <= maxDist
    end)
end

Ems.OnPanelClosed('pharmacy', function()
    openStation = nil
end)

RegisterNUICallback('pharmacyBuy', function(body, cb)
    local key = type(body) == 'table' and body.key or nil
    local amount = type(body) == 'table' and math.tointeger(math.floor(tonumber(body.amount) or 0)) or nil
    local station = openStation
    if not enabled() or not station or not VALID_KEY[key] or not amount or amount < 1 or amount > maxAmount() then
        return cb({ ok = false })
    end
    CreateThread(function()
        local ok, total, extra = Ems.Request('pop_ems:pharmacyBuy', station, key, amount)
        if not ok then
            Ems.NotifyError(total, extra)
            return cb({ ok = false })
        end
        Bridge.Notify(L('pharmacy_bought', amount, L('item_' .. key), tostring(total or 0)), 'success')
        cb({ ok = true })
    end)
end)

------------------------------------------------------------------------
-- PNJ ou zones (en service)
------------------------------------------------------------------------

local function pharmacyOption(stationIndex)
    return {
        {
            label = L('target_pharmacy'), icon = 'fas fa-prescription-bottle-medical', distance = Config.Distances.zone,
            canInteract = function() return Ems.onDuty and Ems.ItemsRequired() end,
            onSelect = function() openPharmacy(stationIndex) end,
        },
    }
end

local function deletePed(i)
    local p = peds[i]
    if not p then return end
    peds[i] = nil
    if p.target then Bridge.Target.Remove(p.target) end
    if DoesEntityExist(p.ped) then
        SetEntityAsMissionEntity(p.ped, true, true)
        DeletePed(p.ped)
    end
end

local function createPed(i, coords)
    local hash = Ems.LoadModel(cfg().ped)
    if not hash then
        if Config.Debug then print(('[pop_ems] invalid pharmacy ped model: %s'):format(tostring(cfg().ped))) end
        return
    end
    local ped = CreatePed(4, hash, coords.x, coords.y, coords.z - 1.0, coords.w or 0.0, false, false)
    SetModelAsNoLongerNeeded(hash)
    if ped == 0 then return end
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    peds[i] = { ped = ped, target = Bridge.Target.AddLocalEntity(ped, pharmacyOption(i)) }
end

local loopToken = 0

local function startPedLoop()
    if pedLoop then return end
    pedLoop = true
    loopToken = loopToken + 1
    local token = loopToken
    CreateThread(function()
        while Ems.onDuty and pedLoop and token == loopToken do
            local pos = GetEntityCoords(PlayerPedId())
            for i, station in ipairs(Config.Stations) do
                local p = station.pharmacy
                if p then
                    local d = #(pos - vec3(p.x, p.y, p.z))
                    if not peds[i] and d < SPAWN_DIST then
                        createPed(i, p)
                    elseif peds[i] and d > DESPAWN_DIST then
                        deletePed(i)
                    end
                end
            end
            Wait(2000)
        end
        if token == loopToken then
            for i in pairs(peds) do deletePed(i) end
            pedLoop = false
        end
    end)
end

local function start()
    if not enabled() then return end
    if cfg().ped then return startPedLoop() end
    for i, station in ipairs(Config.Stations) do
        local p = station.pharmacy
        if p then
            local id = ('pop_ems_pharmacy_%d'):format(i)
            Bridge.Target.AddBoxZone(id, vec3(p.x, p.y, p.z), vec3(1.5, 1.5, 2.0), p.w or 0.0, pharmacyOption(i))
            zones[#zones + 1] = id
        end
    end
end

local function stop()
    pedLoop = false
    loopToken = loopToken + 1 -- l'ancien thread s'arrête à son prochain réveil
    for i in pairs(peds) do deletePed(i) end
    for _, id in ipairs(zones) do Bridge.Target.Remove(id) end
    zones = {}
end

Ems.OnDuty(function(state)
    if state then start() else stop() end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    pedLoop = false
    for _, p in pairs(peds) do
        if DoesEntityExist(p.ped) then DeletePed(p.ped) end
    end
    peds = {}
end)
