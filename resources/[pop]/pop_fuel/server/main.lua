-- pop_fuel: server. Computes the price from the vehicle's shared level (never from a price
-- sent by the client), checks the station and the distance, then charges.
-- (Prix calculé côté serveur, station et distance vérifiées, puis encaissement.)

-- The bridge detects the inventory once, at start. Inside [pop], pop_fuel may start before
-- pop_inventory: refresh the detection when an inventory starts later, so cash is taken from
-- the right place (objet cash de pop_inventory). No hard dependency needed.
local INVENTORIES = { 'pop_inventory', 'ox_inventory', 'qs-inventory', 'qb-inventory', 'ps-inventory' }
AddEventHandler('onResourceStart', function(res)
    if Config.Inventory ~= 'auto' then return end
    for _, name in ipairs(INVENTORIES) do
        if GetResourceState(name) == 'started' then
            if Bridge.Inventory ~= name and Config.Debug then print(('[pop_fuel] inventory: %s (%s)'):format(name, res)) end
            Bridge.Inventory = name
            return
        end
    end
end)

local function nearStation(src)
    for _, coords in ipairs(Config.Stations) do
        if Bridge.IsNear(src, coords, Config.StationRadius) then return true end
    end
    return false
end

Callback.Register('pop_fuel:pay', function(source, netId, method)
    if method ~= 'cash' and method ~= 'bank' then return false end
    if not nearStation(source) then return false, 0, 0, 'too_far' end

    local vehicle = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return false end
    local playerCoords = Bridge.GetCoords(source)
    if not playerCoords or #(GetEntityCoords(vehicle) - playerCoords) > Config.MaxVehicleDistance + 3.0 then
        return false, 0, 0, 'too_far'
    end

    local level = tonumber(Entity(vehicle).state.fuel) or 0.0
    local liters = math.floor(100.0 - math.max(0.0, math.min(100.0, level)))
    if liters < 1 then return false, 0, 0, 'already_full' end
    local price = math.ceil(liters * Config.PricePerLiter)

    if Bridge.GetMoney(source, method) < price
        or not Bridge.RemoveMoney(source, method, price, 'pop_fuel') then
        return false, 0, 0, method == 'cash' and 'no_money_cash' or 'no_money_bank'
    end

    Entity(vehicle).state:set('fuel', 100.0, true)
    return true, liters, price
end)
