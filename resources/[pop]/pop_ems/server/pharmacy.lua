-- pop_ems : pharmacie des hôpitaux. Prix lus uniquement dans Config.Pharmacy.prices.

local KEYS = { bandage = true, kit = true, defib = true }
local BUY_COOLDOWN = 1000 -- ms entre deux achats

local lastBuy = {} -- [src] = GetGameTimer() du dernier achat tenté

-- Débite `total`. Renvoie le moyen utilisé ('free' | 'society' | 'bank' | 'cash'), ou nil + clé d'erreur.
local function pay(src, total)
    -- Pas d'argent en standalone : gratuit (même règle que la facture v1).
    if Bridge.Framework == 'standalone' or total <= 0 then return 'free' end
    if Config.Pharmacy.payWith == 'society' then
        local r = Ems.removeSocietyMoney(total)
        if r == true then return 'society' end
        if r == false then return nil, 'pharmacy_no_funds' end
        -- nil : aucun système de société, le secouriste paie.
    end
    if Bridge.RemoveMoney(src, 'bank', total, 'pop_ems') then return 'bank' end
    if Bridge.RemoveMoney(src, 'cash', total, 'pop_ems') then return 'cash' end
    return nil, 'not_enough_money'
end

local function refund(src, paidWith, total)
    if paidWith == 'society' then
        if not Ems.addSocietyMoney(total) then Ems.log('pharmacy refund to society failed (%d)', total) end
    elseif paidWith == 'bank' or paidWith == 'cash' then
        Bridge.AddMoney(src, paidWith, total, 'pop_ems')
    end
end

Callback.Register('pop_ems:pharmacyBuy', function(src, stationIndex, key, amount)
    local P = Config.Pharmacy
    if type(P) ~= 'table' or P.enabled ~= true or not Ems.ItemsRequired() then return false, 'error' end
    if math.type(stationIndex) ~= 'integer' or type(key) ~= 'string' or not KEYS[key] then return false, 'error' end
    local maxAmount = math.floor(tonumber(P.maxAmount) or 1)
    if math.type(amount) ~= 'integer' or amount < 1 or amount > maxAmount then return false, 'error' end
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end

    local st = Config.Stations[stationIndex]
    if not st or not st.pharmacy then return false, 'error' end
    if not Bridge.IsNear(src, st.pharmacy, Config.Distances.zone + 1.5) then return false, 'too_far' end

    local price = type(P.prices) == 'table' and P.prices[key] or nil
    local item = Config.Items[key]
    if type(price) ~= 'number' or price ~= price or price < 0 or price == math.huge or not item then
        return false, 'error'
    end

    local now = GetGameTimer()
    if lastBuy[src] and now - lastBuy[src] < BUY_COOLDOWN then return false, 'cooldown', 1 end
    lastBuy[src] = now

    if not Bridge.CanCarry(src, item, amount) then return false, 'inventory_full' end

    local total = math.floor(price * amount)
    local paidWith, err = pay(src, total)
    if not paidWith then return false, err end

    -- Débit avant l'objet ; remboursement si l'ajout échoue.
    if not Bridge.AddItem(src, item, amount) then
        refund(src, paidWith, total)
        return false, 'inventory_full'
    end
    Ems.log('%s bought %d x %s for %d (%s)', src, amount, item, total, paidWith)
    return true, total
end)

Bridge.OnPlayerDropped(function(src) lastBuy[tonumber(src) or -1] = nil end)
