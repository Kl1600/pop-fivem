-- pop_vehicleshop : serveur, table VS (helpers, SQL, validation config, export GetSales).

VS = {}

local RES = GetCurrentResourceName()
local SPOT_RADIUS = 3.0       -- m : un point de livraison est occupé si un véhicule est plus près
local RESERVE_MS = 10000      -- ms : réservation d'un point trouvé

--- Log console si Config.Debug.
function VS.Debug(msg, ...)
    if Config.Debug then print(('[%s] ' .. msg):format(RES, ...)) end
end

--- Ligne console toujours affichée (problème de config ou d'installation).
function VS.Warn(msg, ...)
    print(('[%s] ' .. msg):format(RES, ...))
end

------------------------------------------------------------------------
-- Index de la config (construit une fois, jamais modifié ensuite)
------------------------------------------------------------------------

local shops = {}       -- [id] = shop
local categories = {}  -- [id] = category
local catalogs = {}    -- [shopId][model] = entrée valide

for _, cat in ipairs(Config.Categories or {}) do
    if type(cat.id) == 'string' then categories[cat.id] = cat end
end

for i, shop in ipairs(Config.Shops or {}) do
    local id = shop.id
    if type(id) ~= 'string' or id == '' then
        VS.Warn('Config.Shops[%d]: missing id, shop ignored', i)
    elseif shops[id] then
        VS.Warn('Config.Shops[%d]: duplicate id "%s", shop ignored', i, id)
    else
        shops[id] = shop
        local list = {}
        for j, v in ipairs(shop.vehicles or {}) do
            if type(v.model) ~= 'string' or v.model == '' or #v.model > 32 then
                VS.Warn('shop "%s" vehicle %d: invalid model, ignored', id, j)
            elseif not categories[v.category] then
                VS.Warn('shop "%s" vehicle "%s": unknown category "%s", ignored', id, v.model, tostring(v.category))
            elseif math.type(v.price) ~= 'integer' or v.price <= 0 then
                VS.Warn('shop "%s" vehicle "%s": price must be an integer > 0, ignored', id, v.model)
            elseif list[v.model] then
                VS.Warn('shop "%s" vehicle "%s": duplicate model, ignored', id, v.model)
            else
                list[v.model] = v
            end
        end
        catalogs[id] = list
    end
end

-- OneSync obligatoire pour CreateVehicleServerSetter.
VS.OneSync = GetConvar('onesync', 'off') ~= 'off'
if not VS.OneSync then
    VS.Warn('OneSync is disabled: purchases and test drives will be refused (enable onesync in server.cfg)')
end

------------------------------------------------------------------------
-- Accès
------------------------------------------------------------------------

function VS.GetShop(id)
    if type(id) ~= 'string' then return nil end
    return shops[id]
end

--- Entrée valide du catalogue de CETTE concession, ou nil.
function VS.GetVehicle(shop, model)
    if not shop or type(model) ~= 'string' then return nil end
    local list = catalogs[shop.id]
    return list and list[model] or nil
end

function VS.GetCategory(id)
    return categories[id] or {}
end

--- Chaîne de 1 à 32 caractères.
function VS.ValidString(s)
    return type(s) == 'string' and #s >= 1 and #s <= 32
end

function VS.IsNear(src, shop)
    return Bridge.IsNear(src, shop.interact, Config.UseDistance)
end

function VS.IsDead(src)
    if Bridge.IsDead(src) then return true end
    if GetResourceState('pop_death') == 'started' then
        local ok, dead = pcall(function() return exports.pop_death:isDead(src) end)
        if ok and dead == true then return true end
    end
    return false
end

------------------------------------------------------------------------
-- Points de livraison
------------------------------------------------------------------------

-- NOTE: les réservations sont stockées par position (et non par index) : le point d'essai
-- peut être identique à un point de livraison (config par défaut), une seule table couvre les deux.
local reserved = {} -- [shopId] = { { pos = vector3, expires = ms }, ... }

local function isReserved(shopId, pos)
    local list = reserved[shopId]
    if not list then return false end
    local now = GetGameTimer()
    for i = #list, 1, -1 do
        local r = list[i]
        if r.expires <= now then
            table.remove(list, i)
        elseif #(r.pos - pos) < SPOT_RADIUS then
            return true
        end
    end
    return false
end

--- Vrai si aucun véhicule n'est à moins de 3 m du point et qu'il n'est pas réservé.
function VS.IsSpotFree(shop, spot)
    local pos = vector3(spot.x, spot.y, spot.z)
    if isReserved(shop.id, pos) then return false end
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) and #(GetEntityCoords(veh) - pos) < SPOT_RADIUS then
            return false
        end
    end
    return true
end

--- Réserve le point 10 s (le temps que le véhicule apparaisse).
function VS.ReserveSpot(shop, spot)
    local list = reserved[shop.id]
    if not list then
        list = {}
        reserved[shop.id] = list
    end
    list[#list + 1] = { pos = vector3(spot.x, spot.y, spot.z), expires = GetGameTimer() + RESERVE_MS }
end

--- Retire la réservation du point (achat ou essai qui ne se termine pas par un succès).
function VS.ReleaseSpot(shop, spot)
    local list = shop and spot and reserved[shop.id]
    if not list then return end
    local pos = vector3(spot.x, spot.y, spot.z)
    for i = #list, 1, -1 do
        if #(list[i].pos - pos) < 0.1 then
            table.remove(list, i)
            return
        end
    end
end

--- Premier point de livraison libre (réservé) : spot, index ; ou nil.
function VS.FindFreeSpot(shop)
    for i, spot in ipairs(shop.delivery or {}) do
        if VS.IsSpotFree(shop, spot) then
            VS.ReserveSpot(shop, spot)
            return spot, i
        end
    end
    return nil
end

------------------------------------------------------------------------
-- Apparition serveur (OneSync)
------------------------------------------------------------------------

--- Crée le véhicule réseau côté serveur. Renvoie entity, netId ; ou nil.
function VS.Spawn(veh, spot, plate, colorIndex)
    if not VS.OneSync then return nil end
    local hash = GetHashKey(veh.model)
    local vtype = VS.GetCategory(veh.category).type or 'automobile'
    local entity = CreateVehicleServerSetter(hash, vtype, spot.x, spot.y, spot.z, spot.w or 0.0)
    local limit = GetGameTimer() + 3000
    while (not entity or entity == 0 or not DoesEntityExist(entity)) and GetGameTimer() < limit do
        Wait(50)
    end
    if not entity or entity == 0 or not DoesEntityExist(entity) then
        VS.Debug('spawn failed for %s', veh.model)
        return nil
    end
    SetVehicleNumberPlateText(entity, plate)
    -- Couleur posée ici, sur l'entité serveur (index validé dans Config.Colors, sinon la première) :
    -- tous les joueurs la voient, même si le client ne la réapplique pas.
    local c = Config.Colors[colorIndex] or Config.Colors[1]
    if c then SetVehicleColours(entity, c.primary, c.secondary) end
    return entity, NetworkGetNetworkIdFromEntity(entity)
end

------------------------------------------------------------------------
-- SQL
------------------------------------------------------------------------

local CREATE_SALES = [[
CREATE TABLE IF NOT EXISTS `pop_vehicleshop_sales` (
  `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(64)  NOT NULL,
  `plate`      VARCHAR(8)   NOT NULL,
  `model`      VARCHAR(32)  NOT NULL,
  `price`      INT UNSIGNED NOT NULL,
  `payment`    VARCHAR(8)   NOT NULL,
  `shop`       VARCHAR(32)  NOT NULL,
  `created_at` TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `plate` (`plate`),
  KEY `identifier` (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
]]

MySQL.ready(function()
    local ok, err = pcall(MySQL.query.await, CREATE_SALES)
    if not ok then VS.Warn('cannot create table pop_vehicleshop_sales: %s', tostring(err)) end
    Owned.Init()
end)

--- 50 dernières ventes d'un identifiant (plus récentes d'abord), {} si rien.
exports('GetSales', function(identifier)
    if type(identifier) ~= 'string' or identifier == '' then return {} end
    local ok, rows = pcall(MySQL.query.await,
        'SELECT id, identifier, plate, model, price, payment, shop, created_at FROM pop_vehicleshop_sales WHERE identifier = ? ORDER BY id DESC LIMIT 50',
        { identifier })
    return ok and rows or {}
end)
