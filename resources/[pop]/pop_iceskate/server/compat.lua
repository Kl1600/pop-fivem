-- pop_iceskate: server side of the Unbbound (AllSide) integration. Panel variables (prices and
-- deposit editable live), logs to the panel / Discord, death hook. Without Unbbound: config values.
-- (Intégration Unbbound côté serveur, sinon valeurs de config.lua.)

IceServer = {}

local CATEGORY = 'pop_iceskate'

function IceServer.UseUnbbound()
    return Config.Unbbound ~= false and GetResourceState('unbbound') == 'started'
end

local function unb(fn, ...)
    local args = table.pack(...)
    local ok, res = pcall(function() return exports.unbbound[fn](exports.unbbound, table.unpack(args, 1, args.n)) end)
    if not ok and Config.Debug then print(('^3[pop_iceskate] unbbound:%s failed: %s^7'):format(fn, tostring(res))) end
    return ok, res
end

local function priceVar(d) return ('pop_iceskate_price_%d'):format(d.minutes) end

--- Price of a duration and deposit: Unbbound panel variables if declared, else config.lua.
function IceServer.GetPrices(duration)
    local price, deposit = duration.price, Config.Deposit
    if IceServer.UseUnbbound() then
        local ok1, p = unb('getVariable', CATEGORY, priceVar(duration))
        local ok2, d = unb('getVariable', CATEGORY, 'pop_iceskate_deposit')
        if ok1 and tonumber(p) then price = tonumber(p) end
        if ok2 and tonumber(d) then deposit = tonumber(d) end
    end
    return math.max(0, math.floor(price)), math.max(0, math.floor(deposit))
end

--- One log per action (Unbbound panel / Discord category ECONOMY), else console in debug.
function IceServer.Log(src, message, metadata)
    if IceServer.UseUnbbound() then
        local xPlayer = Bridge.GetPlayer(src)
        unb('log', {
            author = Bridge.GetName(src) or GetPlayerName(src) or tostring(src),
            message = message,
            category = 'ECONOMY',
            characterId = xPlayer and xPlayer.charId or nil,
            playerId = xPlayer and xPlayer.player_uuid or nil,
            metadata = metadata,
        })
    elseif Config.Debug then
        print(('[pop_iceskate] %s: %s'):format(src, message))
    end
end

--- Cuffed / zip-tied (Unbbound state bag, read-only).
function IceServer.IsCuffed(src)
    return Player(src).state.cuffed and true or false
end

-- Panel variables: declared on every start (the panel only shows variables declared this start).
CreateThread(function()
    if not IceServer.UseUnbbound() then return end
    unb('registerVariableCategory', CATEGORY, L('var_category'), nil, nil)
    for _, d in ipairs(Config.Durations) do
        unb('registerVariable', priceVar(d), {
            category = CATEGORY, label = L('var_price', d.minutes), type = 'number',
            value = d.price, min = 0, max = 1000, step = 5, unit = '$', runtime = true,
        })
    end
    unb('registerVariable', 'pop_iceskate_deposit', {
        category = CATEGORY, label = L('var_deposit'), type = 'number',
        value = Config.Deposit, min = 0, max = 1000, step = 5, unit = '$', runtime = true,
    })
end)

-- Death screen: stop the glide right away.
CreateThread(function()
    if not IceServer.UseUnbbound() then return end
    unb('listenHook', 'deathscreen:dead', function(src)
        TriggerClientEvent('pop_iceskate:client:forceStop', src)
    end)
end)
