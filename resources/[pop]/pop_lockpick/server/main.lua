-- POP Lockpick : serveur seul juge (jeton unique, durée minimale, distance, objet, tirages).
-- Aucune boucle : tout se passe dans les callbacks start / finish.

local attempts = {} -- [src] = { token, kind, target, started, minMs, maxMs, item, coords }
local lastEnd = {}  -- [src] = GetGameTimer() de la dernière fin de tentative
local history = {}  -- [src] = { GetGameTimer(), ... } débuts de tentatives (fenêtre d'une minute)
local tokenCount = 0

local SEC = Config.Security
local KINDS = { vehicle = true, hotwire = true, door = true }

local BLOCKED_MODELS = {}
for _, m in ipairs(Config.Vehicle.BlockedModels or {}) do
    BLOCKED_MODELS[type(m) == 'string' and joaat(m) or m] = true
end

local function debug(msg, ...)
    if Config.Debug then print(('[pop_lockpick] ' .. msg):format(...)) end
end

local function chance(p)
    p = tonumber(p) or 0
    return p > 0 and math.random() < p
end

local function newToken()
    tokenCount = tokenCount + 1
    return ('%x%08x%08x'):format(tokenCount, math.random(0, 0x7fffffff), math.random(0, 0x7fffffff))
end

local function trimPlate(p)
    return (tostring(p or ''):gsub('^%s*(.-)%s*$', '%1'))
end

-- Objet requis pour ce type de tentative (nil = aucun).
local function itemFor(kind)
    if kind == 'hotwire' then return Config.Hotwire.Item or nil end
    return Config.Item or nil
end

local function breakChanceFor(kind)
    if kind == 'hotwire' then return Config.Hotwire.BreakChance end
    if kind == 'door' then return Config.Doors.BreakChance end
    return Config.Vehicle.BreakChance
end

local function doorlockStarted()
    return GetResourceState('pop_doorlock') == 'started'
end

local function getDoor(id)
    if not doorlockStarted() then return nil end
    local ok, d = pcall(function() return exports.pop_doorlock:GetDoor(id) end)
    return ok and type(d) == 'table' and d or nil
end

------------------------------------------------------------------------
-- Cibles : renvoie (cible valide, coords) ou (nil, clé de langue)
------------------------------------------------------------------------

local function vehicleFromNet(netId)
    netId = math.tointeger(tonumber(netId))
    if not netId then return nil end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return nil end
    return veh
end

local function checkVehicle(src, netId, forHotwire)
    local veh = vehicleFromNet(netId)
    if not veh then return nil, 'error' end
    local vtype = GetVehicleType(veh)
    if not forHotwire and Config.Vehicle.BlockedTypes[vtype] then return nil, 'not_lockpickable' end
    if not forHotwire and BLOCKED_MODELS[GetEntityModel(veh)] then return nil, 'not_lockpickable' end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil, 'error' end
    if forHotwire then
        if GetVehiclePedIsIn(ped, false) ~= veh or GetPedInVehicleSeat(veh, -1) ~= ped then return nil, 'not_driver' end
        if Entity(veh).state.popLockpickHotwired then return nil, 'has_keys' end
    else
        local max = Config.Vehicle.Distance + SEC.DistanceMargin
        if #(GetEntityCoords(ped) - GetEntityCoords(veh)) > max then return nil, 'too_far' end
    end
    return veh, GetEntityCoords(veh)
end

local function checkDoor(src, doorId)
    if not Config.Doors.Enabled then return nil, 'unavailable' end
    doorId = math.tointeger(tonumber(doorId))
    local d = doorId and getDoor(doorId)
    if not d or d.lockpick ~= true then return nil, 'not_lockpickable' end
    if d.state ~= true then return nil, 'not_locked' end
    local c = d.coords
    if not Bridge.IsNear(src, c, (tonumber(d.distance) or 2.5) + SEC.DistanceMargin) then return nil, 'too_far' end
    return doorId, vector3(c.x, c.y, c.z)
end

local function checkTarget(src, kind, target)
    if kind == 'vehicle' then
        if not Config.Vehicle.Enabled then return nil, 'unavailable' end
        return checkVehicle(src, target, false)
    elseif kind == 'hotwire' then
        if not Config.Hotwire.Enabled then return nil, 'unavailable' end
        return checkVehicle(src, target, true)
    end
    return checkDoor(src, target)
end

local function difficultyFor(kind, class)
    local name
    if kind == 'door' then
        name = Config.Doors.Difficulty
    elseif kind == 'hotwire' then
        name = Config.Hotwire.Classes[class]
        if name == nil then name = 'hard' end
    else
        name = Config.Vehicle.Classes[class]
        if name == nil then name = 'medium' end
    end
    if name == false then return nil end
    if not Config.Difficulties[name] then name = 'medium' end
    return name
end

------------------------------------------------------------------------
-- Anti-spam
------------------------------------------------------------------------

local function rateLimited(src, now)
    local last = lastEnd[src]
    if last and now - last < SEC.Cooldown * 1000 then
        return math.ceil((SEC.Cooldown * 1000 - (now - last)) / 1000)
    end
    local list, kept = history[src] or {}, {}
    for _, t in ipairs(list) do
        if now - t < 60000 then kept[#kept + 1] = t end
    end
    history[src] = kept
    if #kept >= SEC.MaxPerMinute then
        return math.ceil((60000 - (now - kept[1])) / 1000)
    end
    return nil
end

------------------------------------------------------------------------
-- Effets
------------------------------------------------------------------------

local function setState(veh, key, value)
    Entity(veh).state:set(key, value, true)
end

local function alertPolice(src, kind, coords, alarm)
    local P = Config.Police
    if not P.Enabled then return end
    local roll = alarm and P.AlarmChance or (P.Chance and P.Chance[kind])
    if not chance(roll) then return end
    local c = { x = coords.x + 0.0, y = coords.y + 0.0, z = coords.z + 0.0 }
    if type(P.Custom) == 'function' then
        local ok, err = pcall(P.Custom, src, kind, c)
        if not ok then print(('[pop_lockpick] Config.Police.Custom error: %s'):format(err)) end
        return
    end
    if GetResourceState('pop_police') ~= 'started' then return end
    local ok, err = pcall(function()
        exports.pop_police:createCall(P.Level, L('police_' .. kind), c, L('police_requester'))
    end)
    if not ok then debug('pop_police createCall failed: %s', tostring(err)) end
end

local function relockLater(doorId)
    local delay = tonumber(Config.Doors.RelockAfter) or 0
    if delay <= 0 then return end
    SetTimeout(delay * 1000, function()
        local d = getDoor(doorId)
        if d and d.state == false then
            pcall(function() exports.pop_doorlock:SetDoorState(doorId, true) end)
        end
    end)
end

local function applySuccess(src, a)
    if a.kind == 'door' then
        local ok, res = pcall(function() return exports.pop_doorlock:SetDoorState(a.target, false) end)
        if not ok or res ~= true then return false end
        relockLater(a.target)
        TriggerEvent('pop_lockpick:doorUnlocked', src, a.target)
        return true
    end
    local veh = vehicleFromNet(a.target)
    if not veh then return false end
    local plate = trimPlate(GetVehicleNumberPlateText(veh))
    if a.kind == 'vehicle' then
        SetVehicleDoorsLocked(veh, 1)
        setState(veh, 'popLockpickUnlock', os.time())
        if Config.Hotwire.BlockStolenEngine then setState(veh, 'popLockpickStolen', true) end
        TriggerEvent('pop_lockpick:vehicleUnlocked', src, a.target, plate)
    else
        setState(veh, 'popLockpickHotwired', true)
        TriggerEvent('pop_lockpick:hotwired', src, a.target, plate)
    end
    return true
end

------------------------------------------------------------------------
-- Callbacks
------------------------------------------------------------------------

Callback.Register('pop_lockpick:start', function(src, kind, target, class)
    if not KINDS[kind] then return false, 'error' end
    if Bridge.IsDead(src) then return false, 'error' end
    local now = GetGameTimer()

    local cur = attempts[src]
    if cur then
        if now - cur.started <= cur.maxMs then return false, 'busy' end
        attempts[src] = nil -- tentative abandonnée (timeout)
        lastEnd[src] = now
    end
    local wait = rateLimited(src, now)
    if wait then return false, 'cooldown', wait end

    class = math.tointeger(tonumber(class)) or -1
    if kind ~= 'door' and (class < 0 or class > 22) then return false, 'error' end

    local item = itemFor(kind)
    if item and not Bridge.HasItem(src, item) then return false, 'missing_item', Config.ItemLabel or item end

    local valid, coords = checkTarget(src, kind, target)
    if not valid then return false, coords end

    local difficulty = difficultyFor(kind, class)
    if not difficulty then return false, 'not_lockpickable' end

    local progressMs = math.floor(tonumber(Config.ProgressTime[kind]) or 0)
    local rounds = Config.Difficulties[difficulty].rounds or 1
    local token = newToken()
    attempts[src] = {
        token = token, kind = kind, target = kind == 'door' and valid or target, started = now,
        minMs = math.max(0, progressMs + rounds * SEC.MinMsPerRound - SEC.Tolerance),
        maxMs = SEC.MaxSeconds * 1000, item = item, coords = coords,
    }
    local h = history[src]
    h[#h + 1] = now
    debug('start %s %s by %d (%s)', kind, tostring(target), src, difficulty)
    return true, token, difficulty, progressMs
end)

Callback.Register('pop_lockpick:finish', function(src, token, result)
    local a = attempts[src]
    if not a or type(token) ~= 'string' or token ~= a.token then return nil end
    attempts[src] = nil -- usage unique
    local now = GetGameTimer()
    lastEnd[src] = now

    if result == 'cancel' then return { ok = false, cancelled = true } end

    local elapsed = now - a.started
    local success
    if result == nil and GetResourceState('pop_skillcheck') ~= 'started' then
        success = chance(Config.NoSkillcheckChance)
    else
        success = result == true
    end
    if elapsed > a.maxMs then
        return { ok = false, reason = 'attempt_failed' }
    end
    if success and elapsed < a.minMs then
        debug('player %d finished too fast (%d ms < %d ms): forced failure', src, elapsed, a.minMs)
        success = false
    end

    -- Recontrôle : la cible doit être toujours valide et le joueur toujours là.
    local valid, reason = checkTarget(src, a.kind, a.target)
    if not valid then
        return { ok = false, reason = reason }
    end
    if a.item and not Bridge.HasItem(src, a.item) then
        return { ok = false, reason = 'missing_item', arg = Config.ItemLabel or a.item }
    end
    if success and Bridge.IsDead(src) then success = false end

    local out = { ok = false, broke = false, alarm = false }
    if success then
        out.ok = applySuccess(src, a)
        if not out.ok then out.reason = 'error' end
    end
    if not out.ok and a.item and chance(breakChanceFor(a.kind)) then
        out.broke = Bridge.RemoveItem(src, a.item, 1)
    end
    if a.kind == 'vehicle' then
        local veh = vehicleFromNet(a.target)
        if veh and chance(out.ok and Config.Vehicle.AlarmChance.success or Config.Vehicle.AlarmChance.fail) then
            setState(veh, 'popLockpickAlarm', os.time())
            out.alarm = true
        end
    end
    alertPolice(src, a.kind, a.coords, out.alarm)
    if not out.ok then TriggerEvent('pop_lockpick:failed', src, a.kind, out.broke, out.alarm) end
    debug('finish %s by %d: ok=%s broke=%s alarm=%s (%d ms)', a.kind, src, tostring(out.ok), tostring(out.broke), tostring(out.alarm), elapsed)
    return out
end)

Callback.Register('pop_lockpick:getDoors', function()
    local list = {}
    if not Config.Doors.Enabled or not doorlockStarted() then return list end
    local ok, doors = pcall(function() return exports.pop_doorlock:GetDoors() end)
    if not ok or type(doors) ~= 'table' then return list end
    for _, d in ipairs(doors) do
        if d.lockpick == true then
            list[#list + 1] = { id = d.id, model = d.model, coords = d.coords, locked = d.state == true }
        end
    end
    return list
end)

------------------------------------------------------------------------
-- Nettoyage
------------------------------------------------------------------------

local function clear(src)
    attempts[src], lastEnd[src], history[src] = nil, nil, nil
end

Bridge.OnPlayerDropped(clear)
Bridge.OnPlayerUnloaded(clear)
