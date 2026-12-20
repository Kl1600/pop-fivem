-- pop_ems : radio EMS (pma-voice) et statut des unités (disponible, en intervention, au repos).

local STATUS_COOLDOWN = 1000 -- ms entre deux changements de statut demandés par le joueur

local lastStatus = {} -- [src] = GetGameTimer() du dernier changement demandé

local function nameOf(src)
    local ok, name = pcall(Bridge.GetName, src)
    if ok and type(name) == 'string' and name ~= '' then return name end
    return GetPlayerName(src) or tostring(src)
end

-- Lignes communes à tous les destinataires, triées par nom.
local function unitRows()
    local rows = {}
    for src, stationIndex in pairs(Ems.duty) do
        local st = Config.Stations[stationIndex]
        rows[#rows + 1] = {
            src = src, name = nameOf(src), status = Ems.status[src] or 'available',
            station = st and st.label or '',
        }
    end
    table.sort(rows, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.src < b.src
    end)
    return rows
end

-- Liste au format pop_ems:client:units, personnalisée pour `src` (mine).
local function listFor(src, rows)
    local list = {}
    for i, r in ipairs(rows) do
        list[i] = { name = r.name, status = r.status, station = r.station, mine = r.src == src }
    end
    return list
end

--- Envoie la liste des unités à chaque EMS en service.
function Ems.broadcastUnits()
    local rows = unitRows()
    for medic in pairs(Ems.duty) do
        TriggerClientEvent('pop_ems:client:units', medic, listFor(medic, rows))
    end
end

------------------------------------------------------------------------
-- Callbacks
------------------------------------------------------------------------

Callback.Register('pop_ems:setStatus', function(src, status)
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    if type(status) ~= 'string' or not Ems.STATUSES[status] then return false, 'error' end
    local now = GetGameTimer()
    if lastStatus[src] and now - lastStatus[src] < STATUS_COOLDOWN then return false, 'cooldown', 1 end
    lastStatus[src] = now
    Ems.setStatus(src, status)
    return true, status
end)

Callback.Register('pop_ems:getUnits', function(src)
    if not Ems.isOnDuty(src) then return false, 'not_on_duty' end
    return true, listFor(src, unitRows())
end)

Bridge.OnPlayerDropped(function(src) lastStatus[tonumber(src) or -1] = nil end)

------------------------------------------------------------------------
-- pma-voice : canal EMS réservé aux EMS en service (contrôle côté serveur)
------------------------------------------------------------------------

local function registerChannelCheck()
    if type(Config.Radio) ~= 'table' or Config.Radio.enabled ~= true then return end
    local channel = tonumber(Config.Radio.channel)
    if not channel or GetResourceState('pma-voice') ~= 'started' then return end
    local ok, err = pcall(function()
        exports['pma-voice']:addChannelCheck(channel, function(player)
            return Ems.isOnDuty(tonumber(player))
        end)
    end)
    if not ok then Ems.log('pma-voice addChannelCheck failed: %s', tostring(err)) end
end

CreateThread(registerChannelCheck)

-- pma-voice (re)démarré après pop_ems : le contrôle est reposé.
AddEventHandler('onServerResourceStart', function(res)
    if res == 'pma-voice' then registerChannelCheck() end
end)

------------------------------------------------------------------------
-- Export
------------------------------------------------------------------------

exports('getStatus', function(src)
    src = math.tointeger(tonumber(src))
    if not src or not Ems.duty[src] then return nil end
    return Ems.status[src]
end)
