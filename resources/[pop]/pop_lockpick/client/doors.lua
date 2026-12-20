-- POP Lockpick : portes pop_doorlock marquées `Lockpick = true`.
-- Liste lue une fois au chargement du personnage ; état tenu à jour par les events de pop_doorlock.

if not Config.Doors.Enabled then return end

local doors = {}     -- [doorId] = { model, coords = vec3, locked = bool }
local targetId = nil

-- Porte crochetable la plus proche de l'entité visée (même règle que pop_doorlock : 1,5 m).
local function findDoor(entity)
    if not entity or entity == 0 then return nil end
    local pos = GetEntityCoords(entity)
    local bestId, bestDist = nil, 1.5
    for id, d in pairs(doors) do
        local dist = #(pos - d.coords)
        if dist <= bestDist then bestId, bestDist = id, dist end
    end
    return bestId
end

local function canLockpick(entity)
    if Lockpick.busy then return false end
    local id = findDoor(entity)
    if not id or not doors[id].locked then return false end
    return not Config.Item or Bridge.HasItem(Config.Item) ~= false
end

local function lockpickDoor(entity)
    local id = findDoor(entity)
    if not id then return end
    CreateThread(function()
        local c = doors[id].coords
        TaskTurnPedToFaceCoord(PlayerPedId(), c.x, c.y, c.z, 800)
        Wait(800)
        Lockpick.Run('door', id, nil)
    end)
end

local function register()
    if targetId then
        Bridge.Target.Remove(targetId)
        targetId = nil
    end
    local models, seen = {}, {}
    for _, d in pairs(doors) do
        local key = tostring(d.model)
        if not seen[key] then
            seen[key] = true
            models[#models + 1] = d.model
        end
    end
    if #models == 0 then return end
    targetId = Bridge.Target.AddModel(models, {
        {
            label = L('target_door'),
            icon = 'fa-solid fa-unlock-keyhole',
            distance = Config.Doors.Distance,
            canInteract = canLockpick,
            onSelect = lockpickDoor,
        },
    })
end

local function add(d)
    if type(d) ~= 'table' or not d.id or not d.model or type(d.coords) ~= 'table' then return end
    local locked = d.locked
    if locked == nil then locked = d.state == true end
    doors[d.id] = { model = d.model, coords = vec3(d.coords.x, d.coords.y, d.coords.z), locked = locked == true }
end

-- À appeler dans un thread.
local function load()
    doors = {}
    if GetResourceState('pop_doorlock') == 'started' then
        for _, d in ipairs(Callback.Await('pop_lockpick:getDoors') or {}) do add(d) end
    end
    register()
end

Bridge.OnPlayerLoaded(load)

-- pop_doorlock redémarré : les ids des portes changent, on relit la liste.
AddEventHandler('onClientResourceStart', function(res)
    if res ~= 'pop_doorlock' then return end
    CreateThread(function()
        Wait(3000) -- pop_doorlock charge ses portes dans un thread au démarrage
        load()
    end)
end)

RegisterNetEvent('pop_doorlock:changeDoorState', function(doorId, state)
    if doors[doorId] then doors[doorId].locked = state == true end
end)

-- Portes ajoutées / supprimées en direct par le Doorbuilder.
RegisterNetEvent('pop_doorlock:addDoors', function(created)
    if type(created) ~= 'table' then return end
    local changed = false
    for _, d in ipairs(created) do
        if type(d) == 'table' and d.lockpick == true then add(d) changed = true end
    end
    if changed then register() end
end)

RegisterNetEvent('pop_doorlock:removeDoors', function(ids)
    if type(ids) ~= 'table' then return end
    local changed = false
    for _, id in ipairs(ids) do
        if doors[id] then doors[id] = nil changed = true end
    end
    if changed then register() end
end)
