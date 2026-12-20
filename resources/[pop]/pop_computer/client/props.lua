-- Props des ordinateurs (config + posés) : apparition/disparition selon la distance et options de target.
-- Un seul thread au repos, toutes les 1500 ms, qui n'existe que s'il y a des ordinateurs connus.

Computer = Computer or {}
Computer.Client = Computer.Client or {}
local C = Computer.Client

local MODEL = joaat(Config.Model)
local SPAWN_DIST = Config.SpawnDistance + 0.0
local DESPAWN_DIST = SPAWN_DIST + 5.0 -- marge : pas de clignotement à la limite
local TICK = 1500

local entries = {}  -- [computerId] = { id, coords = vec3, h, placed, mine, jobs, entity, target }
local isAdmin = false
local running = false

--- Charge un modèle (2 s max). Renvoie true s'il est prêt.
function C.LoadModel(hash)
    if not IsModelInCdimage(hash) then return false end
    if HasModelLoaded(hash) then return true end
    RequestModel(hash)
    local timeout = GetGameTimer() + 2000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(10) end
    return HasModelLoaded(hash)
end

--- Entité du prop d'un ordinateur, ou nil s'il n'est pas apparu.
function C.GetEntity(computerId)
    local e = entries[computerId]
    if e and e.entity and DoesEntityExist(e.entity) then return e.entity end
    return nil
end

local function targetOptions(entry)
    local opts = {
        {
            label = L('use_computer'),
            icon = 'fas fa-desktop',
            distance = Config.InteractDistance,
            canInteract = function() return not C.IsActive() and not C.IsPlacing() end,
            onSelect = function() C.Open(entry.id) end,
        },
    }
    if entry.placed then
        opts[2] = {
            label = L('pickup_computer'),
            icon = 'fas fa-hand',
            distance = Config.InteractDistance,
            canInteract = function() return (entry.mine or isAdmin) and not C.IsActive() and not C.IsPlacing() end,
            onSelect = function() C.Pickup(entry.id) end,
        }
    end
    return opts
end

local function despawn(entry)
    if entry.target then
        Bridge.Target.Remove(entry.target)
        entry.target = nil
    end
    if entry.entity then
        if DoesEntityExist(entry.entity) then DeleteEntity(entry.entity) end
        entry.entity = nil
    end
end

local function spawn(entry)
    if not C.LoadModel(MODEL) then return end
    -- Le chargement a pu céder la main : l'entrée a peut-être été retirée ou déjà créée.
    if entries[entry.id] ~= entry or entry.entity then return end
    local c = entry.coords
    local obj = CreateObjectNoOffset(MODEL, c.x, c.y, c.z, false, false, false)
    SetModelAsNoLongerNeeded(MODEL)
    if obj == 0 then return end
    SetEntityHeading(obj, entry.h)
    FreezeEntityPosition(obj, true)
    SetEntityInvincible(obj, true)
    entry.entity = obj
    entry.target = Bridge.Target.AddLocalEntity(obj, targetOptions(entry))
end

local function startLoop()
    if running then return end
    running = true
    CreateThread(function()
        while next(entries) ~= nil do
            local pos = GetEntityCoords(PlayerPedId())
            -- Copie : spawn() peut céder la main pendant qu'un event modifie la table.
            local list = {}
            for _, e in pairs(entries) do list[#list + 1] = e end
            for i = 1, #list do
                local e = list[i]
                if entries[e.id] == e then
                    local d = #(pos - e.coords)
                    if e.entity then
                        if d > DESPAWN_DIST or not DoesEntityExist(e.entity) then despawn(e) end
                    elseif d < SPAWN_DIST then
                        spawn(e)
                    end
                end
            end
            Wait(TICK)
        end
        running = false
    end)
end

local function addEntry(id, x, y, z, h, placed, mine, jobs)
    x, y, z, h = tonumber(x), tonumber(y), tonumber(z), tonumber(h)
    if not (x and y and z) then return end
    local coords = vector3(x + 0.0, y + 0.0, z + 0.0)
    h = (h or 0.0) + 0.0
    local old = entries[id]
    if old then
        -- Même emplacement : mise à jour de l'affichage seulement (mine).
        if #(old.coords - coords) < 0.01 and math.abs(old.h - h) < 0.01 then
            old.mine = mine == true
            return
        end
        despawn(old)
        entries[id] = nil
    end
    entries[id] = { id = id, coords = coords, h = h, placed = placed, mine = mine == true, jobs = jobs }
    startLoop()
end

local function removeEntry(id)
    local e = entries[id]
    if not e then return end
    entries[id] = nil
    despawn(e)
end

-- Ordinateurs de la config : 'c' .. index.
for i, c in ipairs(Config.Computers or {}) do
    if c.coords then addEntry('c' .. i, c.coords.x, c.coords.y, c.coords.z, c.coords.w, false, false, c.jobs) end
end

-- Ordinateurs posés : liste complète à chaque chargement de personnage (mine / admin changent).
Bridge.OnPlayerLoaded(function()
    local res = Callback.Await('pop_computer:getPlaced')
    if type(res) ~= 'table' or not res.ok or type(res.items) ~= 'table' then return end
    isAdmin = res.admin == true
    local seen = {}
    for _, it in ipairs(res.items) do
        if type(it) == 'table' and type(it.id) == 'string' and it.id:match('^p%d+$') then
            seen[it.id] = true
            addEntry(it.id, it.x, it.y, it.z, it.h, true, it.mine)
        end
    end
    for id, e in pairs(entries) do
        if e.placed and not seen[id] then removeEntry(id) end
    end
end)

RegisterNetEvent('pop_computer:client:placed', function(data)
    if type(data) ~= 'table' or type(data.id) ~= 'string' or not data.id:match('^p%d+$') then return end
    addEntry(data.id, data.x, data.y, data.z, data.h, true, data.mine)
end)

RegisterNetEvent('pop_computer:client:removed', function(id)
    if type(id) ~= 'string' then return end
    removeEntry(id)
end)

--- Ramasser un ordinateur posé (le serveur vérifie propriétaire/admin, distance, place dans l'inventaire).
local picking = false
function C.Pickup(computerId)
    if picking or C.IsActive() then return end
    picking = true
    CreateThread(function()
        local res = Callback.Await('pop_computer:pickup', computerId)
        picking = false
        if type(res) == 'table' and res.ok then
            Bridge.Notify(L('pickup_done'), 'success')
        else
            C.NotifyError(res)
        end
    end)
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, e in pairs(entries) do despawn(e) end
    entries = {}
end)
