-- pop_vehicleshop : état du client, blips, zones, ouverture / fermeture du catalogue, livraison, nettoyage.
-- luacheck: globals VS Preview TestDrive Immersion

VS = { shop = nil, catalog = nil, busy = false, color = 1, FADE_MS = 300 }

local RES = GetCurrentResourceName()
local blips = {}
local catalogs = {}     -- [shopId] = catalogue construit une seule fois
local initialized = false
local opening = false   -- requête d'ouverture en cours
local session = 0       -- incrémenté à chaque ouverture (thread de garde)

local function started(name)
    return GetResourceState(name) == 'started'
end

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

function VS.IsDead()
    if started('pop_death') then
        local ok, dead = pcall(function() return exports.pop_death:isDead() end)
        if ok then return dead == true end
    end
    return IsEntityDead(PlayerPedId())
end

--- Nombre entier (accepte 2.0 venu du JSON), sinon nil.
function VS.ToInt(v)
    if type(v) ~= 'number' then return nil end
    return math.tointeger(v)
end

--- Libellé : config, sinon nom du jeu, sinon nom du modèle.
function VS.VehicleLabel(entry)
    if type(entry.label) == 'string' and entry.label ~= '' then return entry.label end
    local text = GetLabelText(GetDisplayNameFromVehicleModel(GetHashKey(entry.model)))
    if not text or text == '' or text == 'NULL' then return entry.model end
    return text
end

--- Charge un modèle de véhicule (boucle bornée à 5 s). true si chargé.
function VS.LoadModel(hash)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return false end
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(0) end
    return HasModelLoaded(hash)
end

--- Attend la fin d'un fondu au noir de 300 ms (max 1 s). Toute téléportation visible passe par là.
function VS.FadeOut()
    DoScreenFadeOut(VS.FADE_MS)
    local timeout = GetGameTimer() + 1000
    while not IsScreenFadedOut() and GetGameTimer() < timeout do Wait(0) end
end

function VS.ApplyColor(veh, colorIndex)
    local c = Config.Colors[colorIndex]
    if c and veh and veh ~= 0 and DoesEntityExist(veh) then
        SetVehicleColours(veh, c.primary, c.secondary)
    end
end

------------------------------------------------------------------------
-- Catalogue (modèles valides, triés catégorie puis prix)
------------------------------------------------------------------------

local function buildCatalog(shop)
    if catalogs[shop.id] then return catalogs[shop.id] end

    local catOrder = {}
    for i, c in ipairs(Config.Categories) do catOrder[c.id] = i end

    local vehicles, byModel, used = {}, {}, {}
    for _, v in ipairs(shop.vehicles or {}) do
        if type(v.model) == 'string' and catOrder[v.category] and math.type(v.price) == 'integer'
            and v.price > 0 and not byModel[v.model] then
            local hash = GetHashKey(v.model)
            if IsModelInCdimage(hash) and IsModelAVehicle(hash) then
                local item = { model = v.model, label = VS.VehicleLabel(v), category = v.category, price = v.price }
                vehicles[#vehicles + 1] = item
                byModel[v.model] = item
                used[v.category] = true
            end
        end
    end

    table.sort(vehicles, function(a, b)
        local ca, cb = catOrder[a.category], catOrder[b.category]
        if ca ~= cb then return ca < cb end
        if a.price ~= b.price then return a.price < b.price end
        return a.model < b.model
    end)

    local categories = {}
    for _, c in ipairs(Config.Categories) do
        if used[c.id] then categories[#categories + 1] = { id = c.id, label = c.label } end
    end

    local colors = {}
    for i, c in ipairs(Config.Colors) do
        colors[#colors + 1] = { index = i, id = c.id, hex = c.hex }
    end

    local catalog = { categories = categories, vehicles = vehicles, byModel = byModel, colors = colors }
    catalogs[shop.id] = catalog
    return catalog
end

------------------------------------------------------------------------
-- Ouverture / fermeture
------------------------------------------------------------------------

local function guard(shop, id)
    CreateThread(function()
        local origin = vec3(shop.interact.x, shop.interact.y, shop.interact.z)
        while VS.shop == shop and session == id do
            local pos = GetEntityCoords(PlayerPedId())
            if VS.IsDead() or #(pos - origin) > Config.UseDistance then
                VS.CloseShop(true)
                break
            end
            Wait(500)
        end
    end)
end

--- sel (facultatif) = { model, color, payment } : véhicule à présélectionner (retour après une signature annulée).
function VS.OpenShop(shop, sel)
    if VS.busy or opening or VS.IsDead() then return end
    opening = true
    local ok, balance = Callback.Await('pop_vehicleshop:open', shop.id)
    opening = false
    if ok ~= true or type(balance) ~= 'table' then return end
    if VS.busy or VS.IsDead() then return end

    local catalog = buildCatalog(shop)
    session = session + 1
    local color = sel and VS.ToInt(sel.color)
    if not (color and Config.Colors[color]) then color = 1 end
    VS.shop, VS.catalog, VS.busy, VS.color = shop, catalog, true, color

    DisplayRadar(false)
    Preview.Start(shop)
    SendNUIMessage({
        action = 'open',
        locale = Config.Locale,
        currency = Config.Currency,
        speedUnit = Config.SpeedUnit,
        accent = Config.AccentColor,
        shop = { id = shop.id, label = shop.label },
        balance = { cash = tonumber(balance.cash) or 0, bank = tonumber(balance.bank) or 0 },
        categories = catalog.categories,
        vehicles = catalog.vehicles,
        colors = catalog.colors,
        select = sel and { model = sel.model, color = color, payment = sel.payment } or nil,
    })
    SetNuiFocus(true, true)
    guard(shop, session)
    Immersion.FaceSeller(shop)
end

function VS.CloseShop(fromLua)
    if not VS.shop then return end
    if fromLua then
        SendNUIMessage({ action = 'close' })
        SetNuiFocus(false, false)
    end
    Preview.Stop()
    DisplayRadar(true)
    VS.shop, VS.catalog = nil, nil
    VS.busy = false -- TestDrive.Start le remet à true
end

------------------------------------------------------------------------
-- Livraison après un achat réussi (véhicule créé par le serveur)
------------------------------------------------------------------------

--- Facture papier (NUI) : prix, plaque, paiement, concession et date renvoyés par le serveur.
local function showReceipt(data, label)
    SendNUIMessage({
        action = 'receipt',
        data = {
            locale = Config.Locale,
            currency = Config.Currency,
            duration = Config.ReceiptDuration or 8000,
            shop = tostring(data.shop or ''),
            vehicle = label,
            plate = tostring(data.plate or ''),
            price = VS.ToInt(data.price) or 0,
            payment = data.payment == 'cash' and 'cash' or 'bank',
            date = VS.ToInt(data.date),
            keys = data.keys ~= false,
        },
    })
end

function VS.Deliver(data, label)
    VS.CloseShop(true)
    local netId = VS.ToInt(data.netId)
    if not netId then return end

    VS.FadeOut()
    local timeout = GetGameTimer() + 5000
    while not NetworkDoesEntityExistWithNetworkId(netId) and GetGameTimer() < timeout do Wait(50) end

    if not NetworkDoesEntityExistWithNetworkId(netId) then
        DoScreenFadeIn(VS.FADE_MS)
        Bridge.Notify(L('delivery_wait'), 'info')
        showReceipt(data, label)
        return
    end

    local veh = NetToVeh(netId)
    TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
    NetworkRequestControlOfEntity(veh)
    VS.ApplyColor(veh, VS.ToInt(data.color))
    if type(data.plate) == 'string' then SetVehicleNumberPlateText(veh, data.plate) end
    DoScreenFadeIn(VS.FADE_MS)
    Bridge.Notify(L('purchase_success', label, tostring(data.plate or '')), 'success')
    showReceipt(data, label)
    TriggerServerEvent('pop_vehicleshop:server:seated', netId)
end

------------------------------------------------------------------------
-- Blips et zones (une seule fois)
------------------------------------------------------------------------

local function setup()
    if initialized then return end
    initialized = true

    for _, shop in ipairs(Config.Shops) do
        local b = shop.blip
        if b then
            local blip = AddBlipForCoord(shop.interact.x, shop.interact.y, shop.interact.z)
            SetBlipSprite(blip, b.sprite or 326)
            SetBlipColour(blip, b.color or 0)
            SetBlipScale(blip, b.scale or 0.8)
            SetBlipAsShortRange(blip, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(shop.label)
            EndTextCommandSetBlipName(blip)
            blips[#blips + 1] = blip
        end

        -- Avec un vendeur PNJ, l'option est posée sur lui (client/immersion.lua) ; sinon zone fixe.
        if not shop.seller then
            Bridge.Target.AddBoxZone('pop_vehicleshop:' .. shop.id, shop.interact.xyz, vec3(1.5, 1.5, 2.0), shop.interact.w, {
                {
                    label = L('open_shop'),
                    icon = 'fas fa-car',
                    distance = 2.0,
                    canInteract = function() return not VS.busy end,
                    onSelect = function()
                        CreateThread(function() VS.OpenShop(shop) end)
                    end,
                },
            })
        end
    end

    Immersion.StartSellers()
end

Bridge.OnPlayerLoaded(setup)

exports('IsBusy', function() return VS.busy end)

------------------------------------------------------------------------
-- Nettoyage
------------------------------------------------------------------------

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    if TestDrive.active then TestDrive.Stop(nil, true) end
    Preview.Stop()
    RenderScriptCams(false, false, 0, true, true)
    DisplayRadar(true)
    DoScreenFadeIn(0)
    SetNuiFocus(false, false)
    for _, blip in ipairs(blips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
    blips = {}
end)
