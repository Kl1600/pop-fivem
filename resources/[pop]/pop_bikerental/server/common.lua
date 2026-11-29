-- pop_bikerental: shared server functions (loaded first, see fxmanifest).
-- (Fonctions communes du serveur.)

BikeRental = {}

-- The bridge detects the inventory once, at start. Inside [pop], pop_bikerental may start before
-- pop_inventory: refresh the detection when an inventory starts later, so cash is taken from the
-- right place (objet cash de pop_inventory). No hard dependency needed.
local INVENTORIES = { 'pop_inventory', 'ox_inventory', 'qs-inventory', 'qb-inventory', 'ps-inventory' }
AddEventHandler('onResourceStart', function()
    if Config.Inventory ~= 'auto' then return end
    for _, name in ipairs(INVENTORIES) do
        if GetResourceState(name) == 'started' then
            Bridge.Inventory = name
            return
        end
    end
end)

--- Notification with the original style (title + icon).
function BikeRental.Notify(src, title, message, icon)
    Bridge.Notify(src, {
        title = title,
        message = message,
        icon = icon,
        duration = Config.NotifyDuration
    })
end

-- Finds the rental point near the player that offers this model.
-- (The model and spawn point sent by the client are never used as is.)
function BikeRental.FindLocation(src, model)
    for _, loc in ipairs(Config.Locations) do
        if Bridge.IsNear(src, loc.spawnCoords.xyz, Config.MaxRentDistance) then
            for _, v in ipairs(loc.displayVehicles) do
                if v.model == model then return loc end
            end
        end
    end
end
