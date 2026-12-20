-- pop_ems : sac médical. Stock par secouriste (par identifiant), compté par le serveur uniquement.

local KEYS = { bandage = true, kit = true, defib = true }
local TAKE_COOLDOWN = 500 -- ms entre deux prises par joueur

local lastTake = {} -- [src] = GetGameTimer() de la dernière prise

-- Clé de stock : identifiant persistant (une reconnexion ne remet pas le stock à zéro).
local function stockId(src)
    local ok, id = pcall(Bridge.GetIdentifier, src)
    return ok and id or ('src:' .. src)
end

local function fullStock()
    local stock = {}
    local cfg = Config.MedBag.stock or {}
    for k in pairs(KEYS) do
        stock[k] = math.max(0, math.floor(tonumber(cfg[k]) or 0))
    end
    return stock
end

local function copy(stock)
    return { bandage = stock.bandage, kit = stock.kit, defib = stock.defib }
end

--- Appelé par equipTake('bag') : rattache le stock du propriétaire au sac, rempli si le délai
--- Config.MedBag.refill est écoulé ou s'il n'existe pas encore.
function Ems.prepareBag(src, netId)
    local id = stockId(src)
    local s = Ems.bagStock[id]
    if not s or os.time() - s.refilled >= (tonumber(Config.MedBag.refill) or 0) then
        Ems.bagStock[id] = { stock = fullStock(), refilled = os.time() }
        Ems.log('bag stock of %s refilled', id)
    end
    local e = Ems.equipment[netId]
    if e then e.stock = id end
end

-- Sac accessible par src : stock du propriétaire, ou nil + clé d'erreur.
local function access(src, netId)
    if type(Config.MedBag) ~= 'table' or Config.MedBag.enabled ~= true or not Ems.ItemsRequired() then
        return nil, 'error'
    end
    if math.type(netId) ~= 'integer' then return nil, 'error' end
    if not Ems.isOnDuty(src) then return nil, 'not_on_duty' end
    local obj, e = Ems.equipEntity(netId, 'bag')
    if not obj then return nil, 'no_equipment' end
    if not Bridge.IsNear(src, GetEntityCoords(obj), Config.Distances.interact) then return nil, 'too_far' end
    local s = e.stock and Ems.bagStock[e.stock]
    if not s then return nil, 'error' end
    return s.stock
end

Callback.Register('pop_ems:bagOpen', function(src, netId)
    local stock, err = access(src, netId)
    if not stock then return false, err end
    return true, copy(stock)
end)

Callback.Register('pop_ems:bagTake', function(src, netId, key)
    if type(key) ~= 'string' or not KEYS[key] then return false, 'error' end
    local stock, err = access(src, netId)
    if not stock then return false, err end
    local item = Config.Items[key]
    if not item then return false, 'error' end

    local now = GetGameTimer()
    if lastTake[src] and now - lastTake[src] < TAKE_COOLDOWN then return false, 'cooldown', 1 end
    lastTake[src] = now

    if (stock[key] or 0) <= 0 then return false, 'bag_empty' end
    if not Bridge.CanCarry(src, item, 1) then return false, 'inventory_full' end
    -- Le stock ne baisse qu'après un ajout réussi.
    if not Bridge.AddItem(src, item, 1) then return false, 'inventory_full' end
    stock[key] = stock[key] - 1
    Ems.log('%s took %s from bag %d (%d left)', src, key, netId, stock[key])
    return true, copy(stock)
end)

Bridge.OnPlayerDropped(function(src) lastTake[tonumber(src) or -1] = nil end)
