-- pop_flycar: server. Only staff may switch a vehicle to flight; the state lives on the
-- vehicle (state bag "popFly") so everyone sees it fly the same way. (Véhicule volant, staff.)

local PERM = 'pop_flycar.use'

local function unbbound()
    return Config.Unbbound ~= false and GetResourceState('unbbound') == 'started'
end

local function unb(fn, ...)
    local args = table.pack(...)
    return pcall(function() return exports.unbbound[fn](exports.unbbound, table.unpack(args, 1, args.n)) end)
end

local staffGroups = {}
for _, g in ipairs(Config.StaffGroups or {}) do staffGroups[g] = true end

local function isStaff(src)
    if Bridge.IsAdmin(src) then return true end
    -- POP admin menu (pop_admin roles), when it runs.
    if GetResourceState('pop_admin') == 'started' then
        local ok, admin = pcall(function() return exports.pop_admin:IsAdmin(src) end)
        if ok and admin then return true end
    end
    if unbbound() then
        local ok, allowed = unb('can', src, PERM)
        if ok and allowed then return true end
    end
    local p = Bridge.GetPlayer(src)
    local ok, group = pcall(function()
        if p and p.getGroup then return p.getGroup() end
        if p and p.PlayerData then return p.PlayerData.group end
    end)
    return ok and type(group) == 'string' and staffGroups[group] == true
end

CreateThread(function()
    Wait(1000)
    if unbbound() then
        unb('registerPermission', PERM, { label = L('perm_label'), category = 'admin' })
    end
end)

Callback.Register('pop_flycar:isStaff', function(src)
    return isStaff(src)
end)

-- Switch flight on / off for a vehicle the player drives or stands next to.
RegisterNetEvent('pop_flycar:server:toggle', function(netId)
    local src = source
    if not isStaff(src) then
        return TriggerClientEvent('pop_flycar:client:notify', src, L('no_permission'), 'error')
    end
    local veh = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return end
    local ped = GetPlayerPed(src)
    if #(GetEntityCoords(ped) - GetEntityCoords(veh)) > 8.0 then
        return TriggerClientEvent('pop_flycar:client:notify', src, L('too_far'), 'error')
    end
    local on = not Entity(veh).state.popFly
    Entity(veh).state:set('popFly', on or nil, true)
    TriggerClientEvent('pop_flycar:client:notify', src, L(on and 'fly_on' or 'fly_off'), on and 'success' or 'info')
    if unbbound() then
        unb('log', {
            author = Bridge.GetName(src) or GetPlayerName(src) or tostring(src),
            message = L(on and 'log_on' or 'log_off', GetVehicleNumberPlateText(veh) or '?'),
            category = 'ADMIN',
        })
    end
end)
