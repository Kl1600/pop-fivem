-- luacheck: globals Mechanic
-- Prise de service, état, exports et nettoyage des données par joueur.

local function garageOk(i)
    return Mechanic.IsInt(i, 1, #Config.Garages) and Config.Garages[i] ~= nil
end

Callback.Register('pop_mechanic:getState', function(src)
    local isMechanic = Mechanic.IsMechanic(src)
    return { isMechanic = isMechanic, onDuty = isMechanic and Mechanic.OnDuty(src) or false }
end)

Callback.Register('pop_mechanic:toggleDuty', function(src, garage)
    if not garageOk(garage) then return false, 'error' end
    -- NOTE: sans Config.Duty, le service est automatique : rien à basculer.
    if not Config.Duty then return false, 'error' end
    if not Mechanic.IsMechanic(src) then return false, 'wrong_job' end
    if not Bridge.IsNear(src, Config.Garages[garage].duty, Config.Distance.point) then return false, 'too_far' end
    local allowed, left = Mechanic.Cooldown(src, 'duty', 2)
    if not allowed then return false, 'cooldown', left end

    local onDuty = Mechanic.duty[src] == nil
    Mechanic.duty[src] = onDuty and garage or nil
    if not onDuty then Mechanic.repairs[src] = nil end
    TriggerClientEvent('pop_mechanic:client:setDuty', src, onDuty)
    Mechanic.Log('duty %s -> %s (garage %d)', src, tostring(onDuty), garage)
    return true, onDuty
end)

------------------------------------------------------------------------
-- Exports
------------------------------------------------------------------------

--- CanWork sans le test de mort.
exports('IsOnDuty', function(src)
    src = tonumber(src)
    if not src then return false end
    return Mechanic.IsMechanic(src) and Mechanic.OnDuty(src)
end)

exports('GetOnDutyCount', function()
    local n = 0
    if Config.Duty then
        for src in pairs(Mechanic.duty) do
            if Mechanic.OnDuty(src) then n = n + 1 end
        end
    else
        for _, src in ipairs(Bridge.GetPlayers()) do
            if Mechanic.IsMechanic(tonumber(src)) then n = n + 1 end
        end
    end
    return n
end)

------------------------------------------------------------------------
-- Nettoyage (déconnexion, retour au choix du personnage)
------------------------------------------------------------------------

local function clearPlayer(src)
    Mechanic.duty[src] = nil
    Mechanic.repairs[src] = nil
    Mechanic.cooldowns[src] = nil
    for id, q in pairs(Mechanic.quotes) do
        if q.mechanic == src then Mechanic.quotes[id] = nil end
    end
    -- Factures où il est mécano ou client : annulées, l'autre partie est prévenue.
    for id, inv in pairs(Mechanic.invoices) do
        if inv.mechanic == src or inv.target == src then Mechanic.CloseInvoice(id, 'cancelled') end
    end
    Mechanic.PurgeQuotes()
end

Bridge.OnPlayerDropped(clearPlayer)
Bridge.OnPlayerUnloaded(clearPlayer)

------------------------------------------------------------------------
-- Démarrage
------------------------------------------------------------------------

-- NOTE: on ne prévient que si aucun inventaire n'est disponible (standalone avec ox_inventory : pas d'alerte).
if Bridge.Framework == 'standalone' and Config.RequireParts
    and (Bridge.Inventory == 'framework' or Bridge.Inventory == 'none') then
    print('[pop_mechanic] standalone: set Config.RequireParts = false or install an inventory')
end
