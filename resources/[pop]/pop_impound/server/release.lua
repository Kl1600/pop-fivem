-- pop_impound, serveur : registre du guichet (getVehicles), sortie d'un véhicule (release), export IsImpounded.
-- Ordre de la sortie imposé par le SPEC (§10), contre la duplication : propriété, monde, modèle, place,
-- paiement, suppression de la ligne, création, données, clés, filet de sécurité.

local Impound = Impound

local VTYPES = { automobile = true, bike = true, boat = true, heli = true, plane = true }
local METHODS = { cash = true, bank = true }
local SPOT_CLEAR = 3.0     -- m, place de sortie libre
local SPAWN_TIMEOUT = 2000 -- ms, création du véhicule
local MODEL_TIMEOUT = 3000 -- ms, réponse du client à modelInfo
local SPOT_LOCK = 8000     -- ms, place réservée pendant une sortie

-- [lotId:index] = fin de réservation (GetGameTimer) : deux sorties simultanées ne prennent pas la même place.
local spotLock = {}

--- Clé du véhicule si le joueur n'en a pas (tout sous pcall).
function Impound.GiveKeys(src, plate, display)
    if not Config.GiveKeys then return end
    if GetResourceState('pop_inventory') == 'started' then
        pcall(function()
            for _, item in ipairs(exports.pop_inventory:GetPlayerItems(src, 'carkeys') or {}) do
                if type(item) == 'table' and type(item.meta) == 'table' and Impound.NormPlate(item.meta.plate) == plate then
                    return
                end
            end
            exports.pop_inventory:GiveItem(src, 'carkeys', 1, { plate = plate, description = L('key_description', display) })
        end)
    elseif GetResourceState('qb-vehiclekeys') == 'started' then
        pcall(TriggerClientEvent, 'vehiclekeys:client:SetOwner', src, display)
    end
end

-- Première place de sortie libre (aucun véhicule à SPOT_CLEAR m, pas réservée), réservée tout de suite.
-- Renvoie index, vec4, clé de réservation.
local function freeSpot(lot)
    local positions = {}
    for _, v in ipairs(GetAllVehicles()) do
        if DoesEntityExist(v) then positions[#positions + 1] = GetEntityCoords(v) end
    end
    local now = GetGameTimer()
    for i, s in ipairs(lot.spawns) do
        local key = tostring(lot.id) .. ':' .. i
        local free = not (spotLock[key] and spotLock[key] > now)
        if free then
            local c = vector3(s.x, s.y, s.z)
            for _, p in ipairs(positions) do
                if #(p - c) <= SPOT_CLEAR then free = false break end
            end
        end
        if free then
            spotLock[key] = now + SPOT_LOCK
            return i, s, key
        end
    end
    return nil
end

-- Réponse du client à modelInfo, ou nil après MODEL_TIMEOUT ms.
local function awaitModelInfo(src, model)
    local p, done = promise.new(), false
    local function finish(a, b)
        if done then return end
        done = true
        p:resolve({ a, b })
    end
    Callback.Trigger('pop_impound:modelInfo', src, finish, model)
    SetTimeout(MODEL_TIMEOUT, function() finish(nil, nil) end)
    local r = Citizen.Await(p)
    return r[1], r[2]
end

-- Prime de l'agent qui a mis le véhicule en fourrière : payée à la sortie, jamais plus que ce que le propriétaire a payé.
local function payReward(e, price, plate)
    local amount = math.floor(tonumber(Config.Reward and Config.Reward.amount) or 0)
    amount = math.min(amount, price)
    if amount <= 0 or type(e.officerId) ~= 'string' or e.officerId == '' or e.officerId == e.ownerId then return end
    local officerSrc = Impound.FindOnline(e.origin, e.officerId)
    if not officerSrc then return end
    if Bridge.AddMoney(officerSrc, Config.Reward.account or 'bank', amount, 'pop_impound_reward') then
        Bridge.Notify(officerSrc, L('reward', Impound.Money(amount)), 'success')
        Impound.Log('reward %d to %s for %s', amount, officerSrc, plate)
    end
end

------------------------------------------------------------------------
-- Registre
------------------------------------------------------------------------

Callback.Register('pop_impound:getVehicles', function(src, lotId)
    if not Bridge.GetPlayer(src) then return nil, 'error' end
    local lot = Impound.GetLot(lotId)
    if not lot or not lot.ped then return nil, 'error' end
    if Impound.Source() == 'none' then return nil, 'feature_disabled' end
    if not Bridge.IsNear(src, lot.ped.coords, Config.UseDistance) then return nil, 'too_far' end

    local vehicles = {}
    for _, e in ipairs((Impound.ListOwned(src))) do vehicles[#vehicles + 1] = Impound.Public(e) end
    return {
        vehicles = vehicles,
        money = { cash = Bridge.GetMoney(src, 'cash'), bank = Bridge.GetMoney(src, 'bank') },
    }
end)

------------------------------------------------------------------------
-- Sortie
------------------------------------------------------------------------

-- state.refund : remboursement encore possible (appelé par le handler si une erreur Lua interrompt la sortie).
local function release(src, lot, plate, method, state)
    -- 2. Entrée reconstruite pour cette plaque et ce joueur (propriété par owner_id).
    local list = Impound.ListOwned(src, plate)
    local e = list[1]
    if not e or e.plate ~= plate then return false, 'not_owner' end

    -- 3. Copies dans le monde : vivante = refus ; épave occupée = refus ; épave vide = supprimée plus loin.
    local wrecks = {}
    for _, v in ipairs(Impound.EntitiesWithPlate(plate)) do
        if not Impound.IsWrecked(v) then return false, 'vehicle_in_world' end
        if not Impound.IsEmpty(v) then return false, 'vehicle_occupied' end
        wrecks[#wrecks + 1] = v
    end

    -- 4. Modèle disponible chez le client (addon supprimé = refus avant tout paiement).
    local valid, vtype = awaitModelInfo(src, e.model)
    if valid ~= true or type(vtype) ~= 'string' or not VTYPES[vtype] then return false, 'invalid_model' end
    -- NOTE: distance revérifiée après l'attente du client (marge du mode registre : UseDistance + 3 m).
    if not GetPlayerName(src) or not Bridge.IsNear(src, lot.ped.coords, Config.UseDistance + 3.0) then
        return false, 'too_far'
    end

    -- 5. Place de sortie (réservée jusqu'à la fin, libérée en cas d'échec).
    local spot, s, spotKey = freeSpot(lot)
    if not spot then return false, 'spawn_blocked' end
    state.spotKey = spotKey

    -- 6. Paiement (prix recalculé par ListOwned depuis Config.Prices).
    local price = math.max(0, math.floor(tonumber(e.price) or 0))
    local paid = false
    if price > 0 then
        if not Bridge.RemoveMoney(src, method, price, 'pop_impound') then return false, 'not_enough_money' end
        paid = true
    end
    local function refund()
        if paid and Bridge.AddMoney(src, method, price, 'pop_impound_refund') then
            Impound.Log('refund %d (%s) to %s for %s', price, method, src, plate)
        end
        paid = false
    end
    state.refund = refund

    -- 6 bis. Seconde vérification du monde après l'attente du client (origine framework : pas de Forget pour la retirer).
    if e.origin ~= 'persistence' then
        for _, v in ipairs(Impound.EntitiesWithPlate(plate)) do
            if not Impound.IsWrecked(v) or not Impound.IsEmpty(v) then
                refund()
                return false, 'vehicle_in_world'
            end
            local known = false
            for _, w in ipairs(wrecks) do if w == v then known = true break end end
            if not known then wrecks[#wrecks + 1] = v end
        end
    end

    -- 7. Retrait de la fourrière / de la persistance.
    if e.status == 'impounded' then
        local ok, affected = pcall(MySQL.update.await, 'DELETE FROM pop_impound WHERE id = ?', { e.id })
        if not ok or tonumber(affected) ~= 1 then
            refund()
            return false, 'error'
        end
        Impound.plates[plate] = nil
        for _, v in ipairs(wrecks) do Impound.Delete(v) end
    elseif e.origin == 'persistence' then
        -- Forget fait disparaître toute copie chez le joueur qui la détient.
        Impound.Persist('Forget', plate)
        for _, v in ipairs(wrecks) do Impound.Delete(v) end
        Wait(1000)
        for _, v in ipairs(Impound.EntitiesWithPlate(plate)) do
            if Impound.IsEmpty(v) then
                Impound.Delete(v)
            else
                refund()
                Impound.Persist('Restore', plate, e.ownerId, e.props, nil)
                return false, 'vehicle_in_world'
            end
        end
    end

    local function rollback()
        refund()
        if e.status == 'impounded' then
            local ok = pcall(MySQL.insert.await,
                'INSERT INTO pop_impound (plate, owner_id, origin, model, props, reason, officer, officer_id, impounded_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
                { plate, e.ownerId, e.origin, e.model, json.encode(e.props or {}), e.reason, e.officer, e.officerId, e.impoundedAt })
            if ok then Impound.plates[plate] = true end
        elseif e.origin == 'persistence' then
            Impound.Persist('Restore', plate, e.ownerId, e.props, nil)
        end
    end

    -- 8. Création serveur sur la place (le joueur n'est jamais déplacé).
    local okCreate, veh = pcall(CreateVehicleServerSetter, e.model, vtype, s.x + 0.0, s.y + 0.0, s.z + 0.0, s.w + 0.0)
    if not okCreate then veh = nil end
    local deadline = GetGameTimer() + SPAWN_TIMEOUT
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and GetGameTimer() < deadline do Wait(50) end
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        rollback()
        return false, 'error'
    end
    -- NOTE: plaque d'origine si elle correspond (ESX garde parfois des espaces), sinon la plaque normalisée.
    SetVehicleNumberPlateText(veh, e.display)
    SetEntityRoutingBucket(veh, GetPlayerRoutingBucket(src))

    -- 9. Données à appliquer par le client.
    local props = Impound.Copy(e.props)
    if e.status == 'destroyed' then
        props.engineHealth, props.bodyHealth, props.tankHealth, props.health = 1000.0, 1000.0, 1000.0, 1000.0
        props.tyres, props.doorsBroken, props.windowsBroken = {}, {}, {}
    end
    props.plate, props.model = e.display, e.model
    props.x, props.y, props.z, props.heading = s.x, s.y, s.z, s.w

    -- 10. Source.
    if e.origin == 'persistence' then
        Impound.Persist('Restore', plate, e.ownerId, props, src)
    else
        Impound.SetFrameworkState(e.origin, plate, false)
    end

    -- 11. Clés.
    Impound.GiveKeys(src, plate, e.display)

    -- 12. Filet : toute autre copie vide de cette plaque disparaît 10 s plus tard.
    SetTimeout(10000, function()
        for _, v in ipairs(Impound.EntitiesWithPlate(plate)) do
            if v ~= veh and Impound.IsEmpty(v) then Impound.Delete(v) end
        end
    end)

    -- 13. Prime de l'agent (seulement maintenant : le propriétaire a payé et le véhicule est sorti).
    state.refund = nil
    if e.status == 'impounded' then payReward(e, price, plate) end
    Impound.Log('released %s (%s) to %s, %d via %s, spot %d', plate, e.status, src, price, method, spot)
    TriggerEvent('pop_impound:server:released', plate, src, e.status, price, method)
    return true, {
        netId = NetworkGetNetworkIdFromEntity(veh), plate = e.display, props = props,
        price = price, method = method, spot = spot,
    }
end

Callback.Register('pop_impound:release', function(src, lotId, plate, method)
    if not Bridge.GetPlayer(src) then return false, 'error' end
    local lot = Impound.GetLot(lotId)
    if not lot or not lot.ped or type(lot.spawns) ~= 'table' then return false, 'error' end
    if Impound.Source() == 'none' then return false, 'feature_disabled' end
    if not Impound.ready then return false, 'busy' end
    -- 1. Distance (marge : la cible mesure au bord du PNJ, le serveur au centre), méthode, plaque, verrous.
    if not Bridge.IsNear(src, lot.ped.coords, Config.UseDistance + 1.0) then return false, 'too_far' end
    if type(method) ~= 'string' or not METHODS[method] then return false, 'error' end
    if type(plate) ~= 'string' or #plate > 16 then return false, 'error' end
    plate = Impound.NormPlate(plate)
    if plate == '' then return false, 'error' end
    local state = {}
    local ok, a, b = Impound.WithLock(src, plate, function() return release(src, lot, plate, method, state) end)
    -- Erreur Lua après le paiement : on rembourse (sans effet si déjà fait).
    if not ok and state.refund then state.refund() end
    -- Place libérée si la sortie échoue (sinon la réservation expire seule, le véhicule occupe la place).
    if not ok and state.spotKey then spotLock[state.spotKey] = nil end
    return ok, a, b
end)

------------------------------------------------------------------------
-- Export
------------------------------------------------------------------------

exports('IsImpounded', function(plate)
    return Impound.plates[Impound.NormPlate(plate)] == true
end)
