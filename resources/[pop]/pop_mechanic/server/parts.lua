-- luacheck: globals Mechanic
-- Comptoir de pièces : prix relu dans config.lua, paiement espèces puis carte (Config.PayOrder).

--- Paie `price` sur le premier compte suffisant. Renvoie le compte utilisé, ou nil.
local function pay(src, price)
    for _, account in ipairs(Config.PayOrder) do
        if Bridge.GetMoney(src, account) >= price
            and Bridge.RemoveMoney(src, account, price, 'pop_mechanic part') then
            return account
        end
    end
    return nil
end

Callback.Register('pop_mechanic:buyPart', function(src, garage, repair)
    local g = Mechanic.IsInt(garage, 1, #Config.Garages) and Config.Garages[garage]
    local r = type(repair) == 'string' and Mechanic.REPAIR_TYPES[repair] and Config.Repairs[repair]
    if not g or not r then return false, 'error' end
    if not Mechanic.CanWork(src) then return false, Mechanic.WorkError(src) end
    if not Bridge.IsNear(src, g.parts, Config.Distance.point) then return false, 'too_far' end
    local allowed, left = Mechanic.Cooldown(src, 'buy', 1)
    if not allowed then return false, 'cooldown', left end
    if not Bridge.CanCarry(src, r.item, 1) then return false, 'inventory_full' end

    local price = math.floor(tonumber(r.partPrice) or 0)
    local account
    if price > 0 then
        account = pay(src, price)
        if not account then return false, 'not_enough_money' end
    end

    if not Bridge.AddItem(src, r.item, 1) then
        -- Remboursement sur le même compte : l'argent ne disparaît jamais.
        if account then Bridge.AddMoney(src, account, price, 'pop_mechanic refund') end
        return false, 'inventory_full'
    end

    Mechanic.Log('part %s bought by %s (%d on %s)', r.item, src, price, account or 'free')
    return true
end)
