-- pop_vehicleshop : serveur, callbacks open / testDrive / purchase, events seated / endTest.
-- Le serveur est seul juge : prix lu dans la config, distance et mort vérifiées ici, source jamais fournie par le client.

local busy = {}     -- [src] = true pendant un achat ou une autorisation d'essai (verrou anti double clic)
local lastTest = {} -- [src] = os.time() du dernier essai autorisé
local pending = {}  -- [src] = { netId, plate } : livraison en attente de ce joueur
local tests = {}    -- [src] = { veh = entity, plate, expires = os.time() } : véhicule d'essai réseau

local SAFETY_MS = 15000 -- filet : Keys.Persist si le client n'envoie pas seated
local SLOW_MS = 8000    -- achat plus long : le joueur est prévenu que son véhicule l'attend dehors

-- Refus notifié par le serveur ; le client n'affiche rien pour un retour false.
local function deny(src, key, ...)
    Bridge.Notify(src, L(key, ...), 'error')
    return false
end

------------------------------------------------------------------------
-- Véhicules d'essai (réseau, créés par le serveur ; ni clé, ni persistance, ni SQL)
------------------------------------------------------------------------

local function removeTest(src)
    local t = tests[src]
    if not t then return end
    tests[src] = nil
    if t.veh and DoesEntityExist(t.veh) then DeleteEntity(t.veh) end
    -- Si pop_vehiclepersistence a repris le véhicule d'essai (clé d'un autre script), on le lui fait oublier.
    if t.plate and GetResourceState('pop_vehiclepersistence') == 'started' then
        pcall(function()
            if exports.pop_vehiclepersistence:IsTracked(t.plate) then
                exports.pop_vehiclepersistence:Forget(t.plate)
            end
        end)
    end
end

-- Thread d'expiration : ne tourne que tant qu'un essai est en cours.
local sweeping = false
local function startSweeper()
    if sweeping then return end
    sweeping = true
    CreateThread(function()
        while next(tests) do
            Wait(5000)
            local now = os.time()
            for src, t in pairs(tests) do
                if t.expires <= now then
                    VS.Debug('test drive of %s expired', src)
                    removeTest(src)
                end
            end
        end
        sweeping = false
    end)
end

------------------------------------------------------------------------
-- pop_vehicleshop:open
------------------------------------------------------------------------

Callback.Register('pop_vehicleshop:open', function(src, shopId)
    local shop = VS.GetShop(shopId)
    if not shop then return deny(src, 'error') end
    if not Bridge.GetIdentifier(src) then return deny(src, 'error') end
    if not VS.IsNear(src, shop) then return deny(src, 'too_far') end
    if VS.IsDead(src) then return deny(src, 'cannot_now') end
    -- NOTE: un essai en cours compte aussi comme occupé (option la plus sûre).
    if busy[src] or tests[src] then return deny(src, 'busy') end
    return true, { cash = Bridge.GetMoney(src, 'cash'), bank = Bridge.GetMoney(src, 'bank') }
end)

------------------------------------------------------------------------
-- pop_vehicleshop:testDrive (amendement section 14 : véhicule réseau créé ici)
------------------------------------------------------------------------

-- ctx.spot garde le point réservé : libéré par l'appelant si l'essai ne démarre pas.
local function doTestDrive(src, shop, veh, color, ctx)
    -- Point d'essai, sinon premier point de livraison libre.
    local spot = shop.testDrive
    if spot and VS.IsSpotFree(shop, spot) then
        VS.ReserveSpot(shop, spot)
    else
        spot = VS.FindFreeSpot(shop)
    end
    if not spot then return deny(src, 'no_spot') end
    ctx.spot = spot

    local previous = lastTest[src]
    lastTest[src] = os.time()
    -- Plaque propre à cet essai (jamais via Plates) : sert aussi à le retirer de pop_vehiclepersistence.
    local plate = tostring(L('plate_test')):sub(1, 4) .. math.random(1000, 9999)
    local entity, netId = VS.Spawn(veh, spot, plate, color)
    if not entity then
        -- NOTE: échec d'apparition = cooldown non consommé ('error' : rien n'a été payé, pas de 'spawn_failed').
        lastTest[src] = previous
        return deny(src, 'error')
    end

    local duration = Config.TestDrive.Duration
    tests[src] = { veh = entity, plate = plate, expires = os.time() + duration + 5 }
    startSweeper()
    VS.Debug('test drive %s for %s (netId %s)', veh.model, src, netId)
    -- 4e valeur : point réellement utilisé (départ et distance max côté client).
    return true, duration, netId, { x = spot.x, y = spot.y, z = spot.z, w = spot.w or 0.0 }
end

Callback.Register('pop_vehicleshop:testDrive', function(src, shopId, model, color)
    if not VS.ValidString(shopId) or not VS.ValidString(model) then return deny(src, 'error') end
    local shop = VS.GetShop(shopId)
    local veh = VS.GetVehicle(shop, model)
    if not veh then return deny(src, 'error') end
    if not VS.IsNear(src, shop) then return deny(src, 'too_far') end
    if VS.IsDead(src) then return deny(src, 'cannot_now') end
    if busy[src] or tests[src] then return deny(src, 'busy') end
    local left = Config.TestDrive.Cooldown - (os.time() - (lastTest[src] or 0))
    if left > 0 then return deny(src, 'cooldown', left) end
    if not VS.OneSync then return deny(src, 'error') end
    if math.type(color) ~= 'integer' or not Config.Colors[color] then color = 1 end

    busy[src] = true
    local ctx = {}
    local res = table.pack(pcall(doTestDrive, src, shop, veh, color, ctx))
    busy[src] = nil
    if not res[1] or res[2] ~= true then VS.ReleaseSpot(shop, ctx.spot) end
    if not res[1] then
        print(('[pop_vehicleshop] testDrive error: %s'):format(tostring(res[2])))
        return deny(src, 'error')
    end
    return table.unpack(res, 2, res.n)
end)

-- Fin d'essai demandée par le client : n'agit que sur le véhicule d'essai de CE joueur.
RegisterNetEvent('pop_vehicleshop:server:endTest', function()
    removeTest(source)
end)

------------------------------------------------------------------------
-- pop_vehicleshop:purchase (déroulé SPEC 4.1)
------------------------------------------------------------------------

local function refund(src, payment, price)
    if not Bridge.AddMoney(src, payment, price, 'pop_vehicleshop refund') then
        print(('[pop_vehicleshop] REFUND FAILED for %s: %s %d'):format(src, payment, price))
    end
end

-- Étape non critique après l'enregistrement de la vente : une erreur ne doit jamais annuler l'achat.
local function safe(label, fn, ...)
    local ok, res = pcall(fn, ...)
    if not ok then print(('[pop_vehicleshop] %s error: %s'):format(label, tostring(res))) end
    return ok and res
end

-- Filet de 15 s : persistance si le client n'a pas envoyé seated ; acheteur parti avant d'être
-- au volant : le véhicule est retiré du monde (rangé dans la table du framework si inscrit).
local function safetyNet(src, delivery)
    if delivery.seated then return end
    if delivery.dropped or not GetPlayerName(src) then
        if pending[src] == delivery then pending[src] = nil end
        if DoesEntityExist(delivery.entity) then DeleteEntity(delivery.entity) end
        if delivery.owned then safe('Owned.MarkStored', Owned.MarkStored, delivery.plate) end
        return
    end
    if pending[src] ~= delivery then return end
    pending[src] = nil
    Keys.Persist(src, delivery.plate)
end

-- ctx garde la plaque, le point, le paiement et l'entité pour nettoyer même après une erreur Lua.
local function doPurchase(src, shop, veh, colorIndex, payment, ctx)
    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return deny(src, 'error') end
    if not VS.IsNear(src, shop) then return deny(src, 'too_far') end
    if VS.IsDead(src) then return deny(src, 'cannot_now') end
    if not VS.OneSync then return deny(src, 'error') end

    local price = veh.price -- config serveur uniquement
    -- Contrôle bon marché avant de réserver point et plaque (RemoveMoney reste le juge).
    if (tonumber(Bridge.GetMoney(src, payment)) or 0) < price then return deny(src, 'not_enough_money') end

    -- Point de livraison et plaque vérifiés AVANT le paiement.
    local spot = VS.FindFreeSpot(shop)
    if not spot then return deny(src, 'no_spot') end
    ctx.spot = spot
    local plate = Plates.Generate()
    if not plate then return deny(src, 'error') end
    ctx.plate = plate

    -- Joueur parti pendant les vérifications : rien n'est encaissé.
    if not GetPlayerName(src) then return false end
    if not Bridge.RemoveMoney(src, payment, price, 'pop_vehicleshop') then
        return deny(src, 'not_enough_money')
    end
    ctx.paid = { payment = payment, price = price }

    local entity, netId = VS.Spawn(veh, spot, plate, colorIndex)
    if not entity then
        ctx.paid = nil
        refund(src, payment, price)
        return deny(src, 'spawn_failed')
    end
    ctx.entity = entity
    -- Véhicule acheté : gardé si son propriétaire réseau se déconnecte (pop_vehiclepersistence le reprend).
    -- Pas pour le véhicule d'essai, qui doit disparaître avec le joueur.
    SetEntityOrphanMode(entity, 2)

    local ok, id = pcall(MySQL.insert.await,
        'INSERT INTO pop_vehicleshop_sales (identifier, plate, model, price, payment, shop) VALUES (?, ?, ?, ?, ?, ?)',
        { identifier, plate, veh.model, price, payment, shop.id })
    if not ok or not id then
        ctx.paid, ctx.entity = nil, nil
        if DoesEntityExist(entity) then DeleteEntity(entity) end
        refund(src, payment, price)
        return deny(src, 'spawn_failed')
    end
    -- Vente enregistrée : plus de remboursement automatique à partir d'ici, et toujours true en retour.
    ctx.paid, ctx.entity = nil, nil

    local owned = safe('Owned.Register', Owned.Register, src, identifier, veh.model, plate, colorIndex) == true
    if not owned then VS.Debug('owned table not updated for %s (%s)', plate, tostring(Owned.Table)) end
    local keys = safe('Keys.Give', Keys.Give, src, plate, veh.label or veh.model, netId) == true

    -- Livraison en attente + filet : persistance même si le client n'envoie jamais seated.
    local delivery = { netId = netId, plate = plate, entity = entity, owned = owned }
    pending[src] = delivery
    SetTimeout(SAFETY_MS, function() safe('safety net', safetyNet, src, delivery) end)

    local data = { plate = plate, model = veh.model, price = price, payment = payment, shop = shop.id, netId = netId, identifier = identifier }
    VS.Debug('purchase %s by %s (%s) %s %d plate %s', veh.model, src, identifier, payment, price, plate)
    safe('purchased event', TriggerEvent, 'pop_vehicleshop:server:purchased', src, data)
    -- Données de la facture : prix, paiement, concession et date viennent du serveur, jamais du client.
    return true, { netId = netId, plate = plate, color = colorIndex, price = price, payment = payment,
        shop = shop.label or shop.id, date = os.time(), keys = keys }
end

Callback.Register('pop_vehicleshop:purchase', function(src, shopId, model, colorIndex, payment)
    if not VS.ValidString(shopId) or not VS.ValidString(model)
        or math.type(colorIndex) ~= 'integer' or Config.Colors[colorIndex] == nil
        or (payment ~= 'cash' and payment ~= 'bank') then
        return deny(src, 'error')
    end
    local shop = VS.GetShop(shopId)
    local veh = VS.GetVehicle(shop, model)
    if not veh then return deny(src, 'error') end
    -- NOTE: un essai en cours bloque aussi l'achat (option la plus sûre).
    if busy[src] or tests[src] then return deny(src, 'busy') end

    busy[src] = true
    local started = GetGameTimer()
    local ctx = {}
    local res = table.pack(pcall(doPurchase, src, shop, veh, colorIndex, payment, ctx))
    busy[src] = nil
    Plates.Release(ctx.plate)
    if not res[1] or res[2] ~= true then VS.ReleaseSpot(shop, ctx.spot) end

    if not res[1] then
        print(('[pop_vehicleshop] purchase error: %s'):format(tostring(res[2])))
        -- Erreur Lua avant l'enregistrement de la vente : on annule ce qui a été fait.
        if ctx.entity and DoesEntityExist(ctx.entity) then DeleteEntity(ctx.entity) end
        if ctx.paid then refund(src, ctx.paid.payment, ctx.paid.price) end
        return deny(src, 'error')
    end
    -- Achat lent (base de données chargée) : la réponse risque d'arriver après le délai du client.
    if res[2] == true and GetGameTimer() - started > SLOW_MS then
        Bridge.Notify(src, L('delivery_wait'), 'info')
    end
    return table.unpack(res, 2, res.n)
end)

-- Le client est au volant du véhicule acheté : uniquement la livraison en attente de CE joueur.
RegisterNetEvent('pop_vehicleshop:server:seated', function(netId)
    local src = source
    local p = pending[src]
    if math.type(netId) ~= 'integer' or not p or p.netId ~= netId then return end
    pending[src] = nil
    p.seated = true
    Keys.Persist(src, p.plate)
end)

------------------------------------------------------------------------
-- Nettoyage
------------------------------------------------------------------------

Bridge.OnPlayerDropped(function(src)
    -- Livraison en attente : le filet de 15 s retire le véhicule (acheteur parti avant d'être au volant).
    if pending[src] then pending[src].dropped = true end
    busy[src], pending[src], lastTest[src] = nil, nil, nil
    removeTest(src)
end)

Bridge.OnPlayerUnloaded(function(src)
    busy[src], pending[src] = nil, nil
    -- NOTE: changement de personnage = fin de l'essai (le véhicule ne doit pas rester sans conducteur).
    removeTest(src)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(tests) do removeTest(src) end
end)
