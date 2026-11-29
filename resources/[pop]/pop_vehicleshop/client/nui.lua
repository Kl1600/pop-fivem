-- pop_vehicleshop : callbacks NUI du catalogue. `close` et `pop:ready` sont fournis par le bridge.
-- luacheck: globals VS Preview TestDrive Immersion

local inFlight = false -- une requête serveur (essai / achat) à la fois

local function entry(data)
    local catalog = VS.catalog
    if not VS.shop or not catalog or type(data) ~= 'table' or type(data.model) ~= 'string' then return nil end
    return catalog.byModel[data.model]
end

local function colorIndex(v)
    local i = VS.ToInt(v)
    if i and Config.Colors[i] then return i end
    return nil
end

RegisterNUICallback('select', function(data, cb)
    local item = entry(data)
    if not item then return cb({ ok = false }) end
    local stats = Preview.Show(item.model, VS.color)
    if not stats or not VS.shop then return cb({ ok = false }) end
    cb({ ok = true, stats = stats })
end)

RegisterNUICallback('color', function(data, cb)
    local index = VS.shop and type(data) == 'table' and colorIndex(data.index)
    if not index then return cb({ ok = false }) end
    VS.color = index
    Preview.SetColor(index)
    cb({ ok = true })
end)

RegisterNUICallback('rotate', function(data, cb)
    local delta = type(data) == 'table' and tonumber(data.delta)
    if VS.shop and delta and delta == delta then
        Preview.Rotate(math.max(-30.0, math.min(30.0, delta)))
    end
    cb('ok')
end)

RegisterNUICallback('test', function(data, cb)
    local item = entry(data)
    if not item or inFlight then return cb({ ok = false }) end
    local shop = VS.shop
    local color = colorIndex(data.color) or 1

    inFlight = true
    local ok, duration, netId, start = Callback.Await('pop_vehicleshop:testDrive', shop.id, item.model, color)
    inFlight = false

    -- Catalogue fermé pendant l'attente : l'essai n'a plus lieu d'être.
    if VS.shop ~= shop then
        TriggerServerEvent('pop_vehicleshop:server:endTest')
        return cb({ ok = false })
    end

    duration, netId = VS.ToInt(duration), VS.ToInt(netId)
    if ok ~= true or not duration or not netId then
        -- Réponse inattendue après un accord : le serveur retire le véhicule d'essai.
        if ok == true then TriggerServerEvent('pop_vehicleshop:server:endTest') end
        return cb({ ok = false })
    end

    cb({ ok = true })
    VS.CloseShop(true)
    CreateThread(function()
        TestDrive.Start(shop, item.model, color, duration, netId, start)
    end)
end)

-- Achat confirmé : le panneau se ferme (focus rendu), le joueur signe le contrat (geste annulable),
-- puis le serveur, seul juge, encaisse et livre. Signature annulée : retour au catalogue sur le même véhicule.
RegisterNUICallback('buy', function(data, cb)
    local item = entry(data)
    local color = type(data) == 'table' and colorIndex(data.color)
    local payment = type(data) == 'table' and data.payment
    if not item or not color or (payment ~= 'cash' and payment ~= 'bank') or inFlight then
        return cb({ ok = false })
    end
    cb({ ok = true })

    local shop = VS.shop
    inFlight = true
    VS.CloseShop(true)
    VS.busy = true -- CloseShop l'a remis à false : pas de nouvelle ouverture pendant la signature
    CreateThread(function()
        if not Immersion.Sign() then
            inFlight, VS.busy = false, false
            VS.OpenShop(shop, { model = item.model, color = color, payment = payment })
            return
        end

        local ok, result = Callback.Await('pop_vehicleshop:purchase', shop.id, item.model, color, payment)
        inFlight = false
        if ok == true and type(result) == 'table' then
            VS.Deliver(result, item.label)
            VS.busy = false
        elseif ok == nil then
            -- Pas de réponse (délai dépassé) : l'achat a pu aboutir, le véhicule attend devant la concession.
            VS.busy = false
            Bridge.Notify(L('delivery_wait'), 'info')
        else
            -- Refus du serveur (déjà notifié) : retour au catalogue sur le même véhicule.
            VS.busy = false
            if ok ~= true then VS.OpenShop(shop, { model = item.model, color = color, payment = payment }) end
        end
    end)
end)

Bridge.OnUiClose(function() VS.CloseShop(false) end)
