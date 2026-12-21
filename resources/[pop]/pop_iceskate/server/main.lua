-- pop_iceskate: server. Rental (fee + deposit), return (deposit refunded), deposit lost when
-- leaving with the skates. The server alone decides: rink, distance, money, state.
-- (Location, retour, caution perdue si on part avec les patins.)

local rentals = {}  -- [src] = { rink = index, deposit = amount, expires = os.time(), warned = {} }
local cooldowns = {}

local function notify(src, msg, notifyType)
    TriggerClientEvent('pop_iceskate:client:notify', src, msg, notifyType)
end

local function setSkates(src, rink)
    Player(src).state:set('pop_iceskate', rink or nil, true)
end

local function onCooldown(src)
    local now = GetGameTimer()
    if cooldowns[src] and now < cooldowns[src] then return true end
    cooldowns[src] = now + 1500
    return false
end

local function validRink(index)
    index = math.tointeger(tonumber(index))
    return index and Config.Rinks[index] and index or nil
end

local function validDuration(tier)
    tier = math.tointeger(tonumber(tier))
    return tier and Config.Durations[tier] or nil
end

local function nearCounter(src, index)
    local c = Config.Rinks[index].counter.coords
    return Bridge.IsNear(src, vector3(c.x, c.y, c.z), Config.CounterDistance)
end

-- Common checks before a rental. Returns ok, reason, price, deposit, minutes.
local function checkRent(src, index, duration)
    if not Bridge.GetPlayer(src) then return false, L('error') end
    if not index or not duration then return false, L('error') end
    if rentals[src] then return false, L('already_rented') end
    if IceServer.IsCuffed(src) or Bridge.IsDead(src) then return false, L('cuffed') end
    if not nearCounter(src, index) then return false, L('too_far') end
    local price, deposit = IceServer.GetPrices(duration)
    if Bridge.GetMoney(src, Config.Account) < price + deposit then
        return false, L('need_money', price + deposit), price, deposit, duration.minutes
    end
    return true, nil, price, deposit, duration.minutes
end

Callback.Register('pop_iceskate:canRent', function(src, index, tier)
    local ok, reason, price, deposit, minutes = checkRent(src, validRink(index), validDuration(tier))
    if Config.Debug then
        print(('[pop_iceskate] canRent src=%s rink=%s ok=%s reason=%s money=%s'):format(src, tostring(index),
            tostring(ok), tostring(reason), tostring(Bridge.GetMoney(src, Config.Account))))
    end
    return ok, reason, price, deposit, minutes
end)

RegisterNetEvent('pop_iceskate:server:rent', function(index, tier)
    local src = source
    if onCooldown(src) then return end
    index = validRink(index)
    local duration = validDuration(tier)
    local ok, reason, price, deposit, minutes = checkRent(src, index, duration)
    if not ok then return notify(src, reason, 'error') end

    local total = price + deposit
    if total > 0 and not Bridge.RemoveMoney(src, Config.Account, total, 'pop_iceskate rental') then
        return notify(src, L('need_money', total), 'error')
    end
    rentals[src] = { rink = index, deposit = deposit, expires = os.time() + minutes * 60, warned = {} }
    setSkates(src, index)
    notify(src, L('rented', minutes), 'success')
    IceServer.Log(src, L('log_rent', minutes, price, deposit),
        { rink = index, minutes = minutes, price = price, deposit = deposit })
end)

RegisterNetEvent('pop_iceskate:server:return', function(index)
    local src = source
    if onCooldown(src) then return end
    index = validRink(index)
    local r = rentals[src]
    if not r or r.rink ~= index then return notify(src, L('no_skates'), 'error') end
    if not nearCounter(src, index) then return notify(src, L('too_far'), 'error') end

    rentals[src] = nil
    setSkates(src, nil)
    if r.deposit > 0 and Bridge.AddMoney(src, Config.Account, r.deposit, 'pop_iceskate deposit') then
        notify(src, L('returned', r.deposit), 'success')
    else
        notify(src, L('returned_simple'), 'success')
    end
    IceServer.Log(src, L('log_return', r.deposit), { rink = index, deposit = r.deposit })
end)

local function clear(src)
    rentals[src] = nil
    cooldowns[src] = nil
end

-- Rental time and leaving the rink area. Reminders before the end; time up or leaving with
-- the skates = skates taken back, deposit lost. One cheap pass every 3 s over the current
-- renters only (empty table = nothing to do).
local function takeBack(src, r, msg, logMsg)
    rentals[src] = nil
    setSkates(src, nil)
    notify(src, msg, 'error')
    IceServer.Log(src, logMsg, { rink = r.rink, deposit = r.deposit })
end

CreateThread(function()
    while true do
        Wait(3000)
        local now = os.time()
        for src, r in pairs(rentals) do
            local pos = Bridge.GetCoords(src)
            local left = r.expires - now
            if not pos then
                clear(src)
            elseif left <= 0 then
                takeBack(src, r, L('time_up'), L('log_expired', r.deposit))
            elseif #(pos - Config.Rinks[r.rink].zone.center) > Config.AutoReturnDistance then
                takeBack(src, r, L('left_rink'), L('log_lost', r.deposit))
            else
                for _, m in ipairs(Config.TimeWarnings or {}) do
                    if not r.warned[m] and left <= m * 60 then
                        r.warned[m] = true
                        notify(src, L('time_left', m), 'info')
                        break
                    end
                end
            end
        end
    end
end)

Bridge.OnPlayerDropped(clear)
Bridge.OnPlayerUnloaded(function(src)
    if rentals[src] then setSkates(src, nil) end
    clear(src)
end)

-- Restart: nobody keeps skates without a rental known by the server.
AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        if Player(src).state.pop_iceskate then setSkates(src, nil) end
    end
end)
