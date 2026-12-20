-- Démarrage (tables, nettoyage), chargement et départ des joueurs, objet utilisable. Aucune boucle.

Phone = Phone or {}
local RES = GetCurrentResourceName()
local ready = false -- tables créées : avant, le chargement des joueurs attend start()

local function start()
    Phone.DB.Install()
    ready = true
    local purged = Phone.DB.Purge(Config.RetentionDays, os.time())
    if purged > 0 and Config.Debug then print(('[%s] %d old rows deleted'):format(RES, purged)) end
    -- pop_inventory déclare ses objets utilisables dans sa config (voir README, 15.1) : rien à enregistrer ici.
    if Config.Item and Phone.ItemRequired() and Bridge.Inventory ~= 'pop_inventory' then
        Bridge.RegisterUsableItem(Config.Item, function(src) Phone.Open(src) end)
    end
    -- Joueurs déjà connectés (redémarrage de la ressource) : le bridge réémet playerLoaded pour eux.
    for _, p in ipairs(Bridge.GetPlayers()) do
        if not Phone.Numbers.Get(p) then Phone.Numbers.Load(p) end
    end
end

if MySQL and MySQL.ready then
    MySQL.ready(start)
else
    CreateThread(start)
end

Bridge.OnPlayerLoaded(function(src)
    src = tonumber(src)
    if src and ready then Phone.Numbers.Load(src) end
end)

local function forget(src)
    src = tonumber(src)
    if not src then return end
    Phone.Calls.Forget(src)
    Phone.Photos.Forget(src)
    Phone.Services.Forget(src)
    Phone.Limits.Forget(src)
    Phone.Numbers.Unload(src)
end
Bridge.OnPlayerDropped(forget)
Bridge.OnPlayerUnloaded(forget)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RES then return end
    for src in pairs(Phone.Numbers.All()) do
        if Phone.Calls.InCall(src) then Phone.Calls.Forget(src) end
    end
end)
