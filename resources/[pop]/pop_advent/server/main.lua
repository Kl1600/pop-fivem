-- pop_advent: server. One box per player and per day, given only on its day. The server alone
-- decides: date, distance, reward. Claims kept in the resource KVP (no database needed).
-- (Calendrier de l'Avent : une case par joueur et par jour, le jour même.)

local cooldowns = {}

local function unb(fn, ...)
    if Config.Unbbound == false or GetResourceState('unbbound') ~= 'started' then return false end
    local args = table.pack(...)
    return pcall(function() return exports.unbbound[fn](exports.unbbound, table.unpack(args, 1, args.n)) end)
end

-- Today in the configured time zone: { year, month, day }.
local function today()
    local t = os.date('!*t', os.time() + (Config.UtcOffset or 0) * 3600)
    if Config.TestDay then t.month, t.day = Config.Month, Config.TestDay end
    return t
end

local function claimKey(t, ident)
    return ('claim:%d:%d:%s'):format(t.year, t.day, ident)
end

local function rewardText(r)
    local parts = {}
    if r.money and (r.money.amount or 0) > 0 then parts[#parts + 1] = L('reward_money', r.money.amount) end
    for _, it in ipairs(r.items or {}) do parts[#parts + 1] = L('reward_item', it.count or 1, it.label or it.name) end
    return table.concat(parts, ' + ')
end

local function log(src, message, metadata)
    if not unb('log', {
        author = Bridge.GetName(src) or GetPlayerName(src) or tostring(src),
        message = message, category = 'ECONOMY', metadata = metadata,
    }) and Config.Debug then
        print(('[pop_advent] %s: %s'):format(src, message))
    end
end

-- State of the calendar for this player: days = { { day, state = 'open'|'today'|'later'|'missed' } }.
Callback.Register('pop_advent:state', function(src)
    local t, ident = today(), Bridge.GetIdentifier(src)
    local out = {}
    local days = {}
    for d in pairs(Config.Days) do days[#days + 1] = d end
    table.sort(days)
    for _, d in ipairs(days) do
        local state
        local opened = ident and GetResourceKvpInt(claimKey({ year = t.year, day = d }, ident)) == 1
        if opened then state = 'open'
        elseif t.month ~= Config.Month then state = t.month < Config.Month and 'later' or 'missed'
        elseif d > t.day then state = 'later'
        elseif d == t.day then state = 'today'
        else state = 'missed' end
        out[#out + 1] = { day = d, state = state, reward = rewardText(Config.Days[d]) }
    end
    return out
end)

RegisterNetEvent('pop_advent:server:open', function()
    local src = source
    local now = GetGameTimer()
    if cooldowns[src] and now < cooldowns[src] then return end
    cooldowns[src] = now + 2000

    local notify = function(msg, kind) TriggerClientEvent('pop_advent:client:notify', src, msg, kind) end
    if not Bridge.GetPlayer(src) then return end
    local c = Config.Clerk.coords
    if not Bridge.IsNear(src, vector3(c.x, c.y, c.z), Config.Clerk.serverDistance) then return notify(L('too_far'), 'error') end

    local t = today()
    local reward = t.month == Config.Month and Config.Days[t.day] or nil
    if not reward then
        local first = math.huge
        for d in pairs(Config.Days) do first = math.min(first, d) end
        if t.month == Config.Month and t.day > first then return notify(L('finished'), 'info') end
        return notify(L('not_yet', first), 'info')
    end

    local ident = Bridge.GetIdentifier(src)
    if not ident then return notify(L('error'), 'error') end
    local key = claimKey(t, ident)
    if GetResourceKvpInt(key) == 1 then return notify(L('already'), 'info') end

    for _, it in ipairs(reward.items or {}) do
        if not Bridge.CanCarry(src, it.name, it.count or 1) then return notify(L('inventory_full'), 'error') end
    end
    SetResourceKvpInt(key, 1) -- before giving: a double click can never pay twice
    if reward.money and (reward.money.amount or 0) > 0 then
        Bridge.AddMoney(src, reward.money.account or 'cash', reward.money.amount, 'pop_advent')
    end
    for _, it in ipairs(reward.items or {}) do Bridge.AddItem(src, it.name, it.count or 1) end

    local text = rewardText(reward)
    TriggerClientEvent('pop_advent:client:opened', src, t.day, text)
    log(src, L('log_open', t.day, text), { day = t.day })
end)

Bridge.OnPlayerDropped(function(src) cooldowns[src] = nil end)
