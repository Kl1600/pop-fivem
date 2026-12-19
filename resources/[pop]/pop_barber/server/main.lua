-- POP Barber, serveur : le prix est recalculé ici à partir des catégories, jamais pris du client.

local PRICES = {}
for _, c in ipairs(Config.Categories) do PRICES[c.id] = c.price end
local busy = {}

Callback.Register('pop_barber:buy', function(src, shop, cats)
    local s = Config.Shops[tonumber(shop) or 0]
    if not s or type(cats) ~= 'table' or busy[src] then return false, 'error' end
    local ped = GetPlayerPed(src)
    if ped == 0 or #(GetEntityCoords(ped) - s.coords) > 15.0 then return false, 'too_far' end
    local total, seen = 0, {}
    for _, id in ipairs(cats) do
        if type(id) == 'string' and PRICES[id] and not seen[id] then seen[id] = true total = total + PRICES[id] end
    end
    if total == 0 then return false, 'nothing' end
    busy[src] = true
    local ok = false
    if (Bridge.GetMoney(src, 'cash') or 0) >= total then ok = Bridge.RemoveMoney(src, 'cash', total, 'pop_barber')
    elseif (Bridge.GetMoney(src, 'bank') or 0) >= total then ok = Bridge.RemoveMoney(src, 'bank', total, 'pop_barber') end
    busy[src] = nil
    if not ok then return false, 'not_enough_money' end
    return true, total
end)

AddEventHandler('playerDropped', function() busy[source] = nil end)
