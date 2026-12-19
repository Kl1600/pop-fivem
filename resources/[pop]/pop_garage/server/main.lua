-- POP Garage, serveur : véhicules possédés (ESX owned_vehicles, QBCore / Qbox player_vehicles).
-- Le serveur vérifie tout : propriétaire, état rangé, distance au garage, prix de récupération.

local FW = Bridge.Framework
local busy = {}
local GARAGES = {}
for _, g in ipairs(Config.Garages) do GARAGES[g.id] = g end

local function cleanPlate(p) return type(p) == 'string' and p:upper():gsub('%s', ''):sub(1, 8) or '' end

local function decode(s)
    if type(s) ~= 'string' or s == '' then return {} end
    local ok, t = pcall(json.decode, s)
    return ok and type(t) == 'table' and t or {}
end

local function nearGarage(src, g)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    return #(GetEntityCoords(ped) - g.point) <= (g.radius or 25.0) + 10.0
end

-- Un véhicule de cette plaque existe-t-il dans le monde ?
local function inWorld(plate)
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) and cleanPlate(GetVehicleNumberPlateText(veh)) == plate then return veh end
    end
    return nil
end

-- Lecture uniforme : { plate, props, model, state = 'in' | 'out' | 'impound' }
local DB = {}
if FW == 'esx' then
    function DB.list(owner)
        local rows = MySQL.query.await("SELECT plate, vehicle, stored FROM owned_vehicles WHERE owner = ? AND (type = 'car' OR type IS NULL)", { owner }) or {}
        local out = {}
        for _, r in ipairs(rows) do
            local props = decode(r.vehicle)
            out[#out + 1] = { plate = cleanPlate(r.plate), props = props, model = props.model, state = (r.stored == 1 or r.stored == true) and 'in' or 'out' }
        end
        return out
    end
    function DB.get(owner, plate)
        local r = MySQL.single.await("SELECT plate, vehicle, stored FROM owned_vehicles WHERE owner = ? AND REPLACE(UPPER(plate), ' ', '') = ?", { owner, plate })
        if not r then return nil end
        local props = decode(r.vehicle)
        return { plate = plate, props = props, model = props.model, state = (r.stored == 1 or r.stored == true) and 'in' or 'out' }
    end
    function DB.setState(plate, stored, props)
        if props then
            MySQL.update.await("UPDATE owned_vehicles SET stored = ?, vehicle = ? WHERE REPLACE(UPPER(plate), ' ', '') = ?", { stored and 1 or 0, json.encode(props), plate })
        else
            MySQL.update.await("UPDATE owned_vehicles SET stored = ? WHERE REPLACE(UPPER(plate), ' ', '') = ?", { stored and 1 or 0, plate })
        end
    end
else -- qbcore / qbox
    local STATE = { [0] = 'out', [1] = 'in', [2] = 'impound' }
    local function row2(r)
        local props = decode(r.mods)
        props.model = props.model or tonumber(r.hash) or r.vehicle
        if r.fuel then props.fuelLevel = props.fuelLevel or tonumber(r.fuel) end
        if r.engine then props.engineHealth = props.engineHealth or tonumber(r.engine) end
        if r.body then props.bodyHealth = props.bodyHealth or tonumber(r.body) end
        return { plate = cleanPlate(r.plate), props = props, model = props.model, state = STATE[tonumber(r.state) or 0] or 'out' }
    end
    function DB.list(owner)
        local rows = MySQL.query.await('SELECT plate, vehicle, hash, mods, state, fuel, engine, body FROM player_vehicles WHERE citizenid = ?', { owner }) or {}
        local out = {}
        for _, r in ipairs(rows) do out[#out + 1] = row2(r) end
        return out
    end
    function DB.get(owner, plate)
        local r = MySQL.single.await("SELECT plate, vehicle, hash, mods, state, fuel, engine, body FROM player_vehicles WHERE citizenid = ? AND REPLACE(UPPER(plate), ' ', '') = ?", { owner, plate })
        return r and row2(r) or nil
    end
    function DB.setState(plate, stored, props, garage)
        if props then
            MySQL.update.await("UPDATE player_vehicles SET state = ?, mods = ?, garage = ?, fuel = ?, engine = ?, body = ? WHERE REPLACE(UPPER(plate), ' ', '') = ?",
                { stored and 1 or 0, json.encode(props), garage, math.floor(tonumber(props.fuelLevel) or 100), math.floor(tonumber(props.engineHealth) or 1000),
                  math.floor(tonumber(props.bodyHealth) or 1000), plate })
        else
            MySQL.update.await("UPDATE player_vehicles SET state = ? WHERE REPLACE(UPPER(plate), ' ', '') = ?", { stored and 1 or 0, plate })
        end
    end
end

-- Liste pour la NUI : véhicule rangé, sorti (dans le monde), introuvable (récupérable contre Config.ReturnFee) ou en fourrière.
Callback.Register('pop_garage:list', function(src, gid)
    local g = GARAGES[gid]
    local owner = Bridge.GetIdentifier(src)
    if not g or not owner or FW == 'standalone' then return false end
    if not nearGarage(src, g) then return false, 'garage_far' end
    local list = {}
    for _, v in ipairs(DB.list(owner)) do
        local state = v.state
        if state == 'out' and not inWorld(v.plate) then state = 'lost' end
        list[#list + 1] = {
            plate = v.plate, model = v.model, state = state,
            fuel = tonumber(v.props.fuelLevel) or 100, engine = tonumber(v.props.engineHealth) or 1000, body = tonumber(v.props.bodyHealth) or 1000,
        }
    end
    return true, list, Config.ReturnFee
end)

-- Sortie : rangé, ou introuvable contre paiement. Le client fait apparaître le véhicule avec ces propriétés.
Callback.Register('pop_garage:take', function(src, gid, plate)
    local g = GARAGES[gid]
    local owner = Bridge.GetIdentifier(src)
    plate = cleanPlate(plate)
    if not g or not owner or plate == '' or busy[src] then return false, 'error' end
    if not nearGarage(src, g) then return false, 'garage_far' end
    busy[src] = true
    local v = DB.get(owner, plate)
    local ok, reason, arg = false, 'not_owner', nil
    if v then
        if v.state == 'in' then
            ok = true
        elseif v.state == 'out' and not inWorld(plate) and Config.ReturnFee ~= false then
            if Config.ReturnFee > 0 and not Bridge.RemoveMoney(src, 'bank', Config.ReturnFee, 'pop_garage return') then
                reason = 'not_enough_money'
            else
                ok, reason, arg = true, 'fee_paid', Config.ReturnFee
            end
        else
            reason = 'not_stored'
        end
    end
    if ok then DB.setState(plate, false) end
    busy[src] = nil
    if not ok then return false, reason end
    v.props.plate = v.props.plate or plate
    return true, v.props, v.model, reason == 'fee_paid' and arg or nil
end)

-- Rangement : le joueur conduit un véhicule à lui, dans la zone du garage.
Callback.Register('pop_garage:store', function(src, gid, netId, props)
    local g = GARAGES[gid]
    local owner = Bridge.GetIdentifier(src)
    if not g or not owner or type(props) ~= 'table' then return false, 'error' end
    if not nearGarage(src, g) then return false, 'garage_far' end
    local veh = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if veh == 0 or not DoesEntityExist(veh) or GetPedInVehicleSeat(veh, -1) ~= GetPlayerPed(src) then return false, 'error' end
    local plate = cleanPlate(GetVehicleNumberPlateText(veh))
    local v = DB.get(owner, plate)
    if not v then return false, 'not_owner' end
    if #json.encode(props) > 16000 then return false, 'error' end
    props.plate = GetVehicleNumberPlateText(veh)
    props.model = GetEntityModel(veh)
    DB.setState(plate, true, props, g.id)
    DeleteEntity(veh)
    return true
end)

AddEventHandler('playerDropped', function() busy[source] = nil end)
