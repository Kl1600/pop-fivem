-- Chargement des portes, liste pour les clients et changement d'état.

-- Init : Config.Doors (statique + overrides) puis doors.json (Doorbuilder)
CreateThread(function()
    Doorlock.LoadOverrides()
    for i, group in ipairs(Config.Doors) do
        Doorlock.RegisterGroup(group, 'config', i)
    end

    local raw = LoadResourceFile(Doorlock.resName, 'doors.json')
    if raw and raw ~= '' then
        local ok, decoded = pcall(json.decode, raw)
        if ok and type(decoded) == 'table' then
            for _, group in ipairs(decoded) do
                Doorlock.RegisterGroup(group, 'json')
            end
        end
    end

    Doorlock.Debug(L('doors_loaded', Doorlock.nextDoorId - 1, Doorlock.nextGid - 1))
end)

Callback.Register('pop_doorlock:getDoors', function()
    local list = {}
    for id in pairs(Doorlock.doors) do
        list[#list + 1] = Doorlock.DoorPayload(id)
    end
    return list
end)

RegisterNetEvent('pop_doorlock:changeState', function(doorId, state)
    local src = source
    if type(state) ~= 'boolean' or type(doorId) ~= 'number' then return end
    if Doorlock.doorState[doorId] == nil then return end
    -- Le joueur doit être près de la porte
    local d = Doorlock.doors[doorId]
    if not Bridge.IsNear(src, d.coords, (d.distance or 2.5) + 5.0) then return end
    if not Doorlock.PlayerHasAccess(src, doorId) then
        TriggerClientEvent('pop_doorlock:denied', src)
        return
    end

    Doorlock.doorState[doorId] = state
    TriggerClientEvent('pop_doorlock:changeDoorState', -1, doorId, state)
    TriggerClientEvent('pop_doorlock:toggled', src, state)
end)

------------------------------------------------------------------------
-- Exports serveur (autres ressources, ex. pop_lockpick). Server-side only.
-- L'appelant a déjà fait ses propres contrôles (distance, objet...) : aucun contrôle de joueur ici.
------------------------------------------------------------------------

local function doorInfo(id)
    local d = Doorlock.doors[id]
    if not d then return nil end
    return {
        id = id, model = d.model, distance = d.distance, lockpick = d.lockpick == true,
        coords = { x = d.coords.x, y = d.coords.y, z = d.coords.z }, state = Doorlock.doorState[id] == true,
    }
end

--- { id, model, coords, distance, lockpick, state } (state : true = verrouillée) ou nil.
exports('GetDoor', function(doorId)
    return doorInfo(tonumber(doorId))
end)

--- Liste de toutes les portes (même format que GetDoor).
exports('GetDoors', function()
    local list = {}
    for id in pairs(Doorlock.doors) do list[#list + 1] = doorInfo(id) end
    return list
end)

--- Verrouille (true) ou déverrouille (false) une porte et prévient tous les clients. Renvoie true si appliqué.
exports('SetDoorState', function(doorId, locked)
    doorId = tonumber(doorId)
    if type(locked) ~= 'boolean' or not doorId or Doorlock.doorState[doorId] == nil then return false end
    Doorlock.doorState[doorId] = locked
    TriggerClientEvent('pop_doorlock:changeDoorState', -1, doorId, locked)
    return true
end)
