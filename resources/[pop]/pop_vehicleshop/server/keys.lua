-- pop_vehicleshop : serveur, table Keys (clé du véhicule acheté + persistance).
-- Appelé uniquement depuis le déroulé de pop_vehicleshop:purchase (aucun event « donne-moi une clé »).

Keys = {}

--- Donne la clé : objet 'carkeys' de pop_inventory s'il est lancé, sinon Config.GiveKeys.
function Keys.Give(src, plate, label, netId)
    if GetResourceState('pop_inventory') == 'started' then
        -- NOTE: GiveItem de pop_inventory appelle déjà OnKeyGranted pour un 'carkeys' avec plaque ;
        -- l'appel est idempotent (vidage de cache + resync), Keys.Persist le refait une fois le joueur au volant.
        local ok, res = pcall(function()
            return exports.pop_inventory:GiveItem(src, 'carkeys', 1,
                { plate = plate, model = label, description = L('key_description', plate) })
        end)
        if not ok or res ~= true then VS.Debug('carkeys not given to %s (%s)', src, plate) end
        return ok and res == true
    end
    if type(Config.GiveKeys) ~= 'function' then return false end
    local ok, err = pcall(Config.GiveKeys, src, plate, netId)
    if not ok then VS.Debug('Config.GiveKeys error: %s', tostring(err)) end
    return ok
end

--- Prévient pop_vehiclepersistence (le joueur doit être au volant).
function Keys.Persist(src, plate)
    if GetResourceState('pop_vehiclepersistence') ~= 'started' then return end
    local ok, err = pcall(function() exports.pop_vehiclepersistence:OnKeyGranted(src, plate) end)
    if not ok then VS.Debug('OnKeyGranted error: %s', tostring(err)) end
end
