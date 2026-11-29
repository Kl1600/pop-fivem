-- luacheck: globals Mechanic
-- Diagnostic : lecture de l'état réel du véhicule et devis figé côté serveur.

local lastQuoteId = 0

--- Kilométrage via pop_kilometrage (1 s max), sinon nil.
local function readMileage(plate)
    if GetResourceState('pop_kilometrage') ~= 'started' then return nil end
    local p, done = promise.new(), false
    local function finish(v)
        if done then return end
        done = true
        p:resolve(tonumber(v))
    end
    SetTimeout(1000, function() finish(nil) end)
    local ok, ret = pcall(function()
        return exports.pop_kilometrage:GetMileage(plate, finish)
    end)
    -- Réponse par callback, ou valeur renvoyée directement selon la version.
    if not ok then finish(nil) elseif tonumber(ret) then finish(ret) end
    return Citizen.Await(p)
end

local function price(rtype)
    local r = Config.Repairs[rtype]
    return r and math.floor(tonumber(r.price) or 0) or 0
end

--- Lignes du devis, dans l'ordre du SPEC (§9), ids de 1 à n.
local function buildLines(state)
    local list = {}
    local function add(rtype, amount, wheel)
        list[#list + 1] = { id = #list + 1, type = rtype, wheel = wheel, amount = amount }
    end
    local fee = math.floor(tonumber(Config.Diagnostic.fee) or 0)
    if fee > 0 then add('diagnostic', fee) end
    local tankType = state.electric and 'battery' or 'tank'
    for _, rtype in ipairs({ 'engine', 'body', tankType }) do
        if Mechanic.IsDamaged(state, rtype) and price(rtype) > 0 then add(rtype, price(rtype)) end
    end
    if price('tyre') > 0 then
        for _, wheel in ipairs(state.tyres) do add('tyre', price('tyre'), wheel) end
    end
    return list
end

Callback.Register('pop_mechanic:diagnose', function(src, netId)
    if not Mechanic.CanWork(src) then return false, Mechanic.WorkError(src) end
    local veh = Mechanic.GetVehicle(src, netId)
    if not veh then return false, 'no_vehicle' end
    if Mechanic.InVehicle(src) then return false, 'in_vehicle' end
    local allowed, left = Mechanic.Cooldown(src, 'diagnose', Config.Diagnostic.cooldown)
    if not allowed then return false, 'cooldown', left end

    local state = Mechanic.ReadVehicle(veh)
    local list = buildLines(state)

    -- Un devis actif par mécano : le nouveau remplace l'ancien.
    Mechanic.PurgeQuotes()
    for id, q in pairs(Mechanic.quotes) do
        if q.mechanic == src then Mechanic.quotes[id] = nil end
    end

    lastQuoteId = lastQuoteId + 1
    local lines = {}
    for _, l in ipairs(list) do lines[l.id] = l end
    Mechanic.quotes[lastQuoteId] = {
        id = lastQuoteId, mechanic = src, netId = netId, plate = state.plate,
        wheels = state.bike and 2 or nil,
        lines = lines, list = list,
        expires = os.time() + Config.Billing.quoteTTL, billed = false,
    }

    local systems = {
        engine = { status = Mechanic.Status(state.engine) },
        body = { status = Mechanic.Status(state.body) },
        tyres = { burst = state.tyres },
    }
    systems[state.electric and 'battery' or 'tank'] = { status = Mechanic.Status(state.tank) }

    local diag = {
        quoteId = lastQuoteId,
        plate = state.plate,
        electric = state.electric,
        wheels = state.bike and 2 or nil,
        inWorkshop = Mechanic.GarageAt(src) ~= nil,
        mileage = readMileage(state.plate),
        systems = systems,
        lines = list,
    }
    Mechanic.Log('diagnose %s by %s: quote %d (%d lines)', state.plate, src, lastQuoteId, #list)
    return true, diag
end)
