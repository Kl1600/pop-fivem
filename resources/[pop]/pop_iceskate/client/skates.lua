-- pop_iceskate: visible skates. Every client shows a skate under each foot of the players
-- around it who rent skates (player state bag 'pop_iceskate'). Local props only: nothing is
-- networked. One cheap pass per second; nothing happens if the model is not streamed.
-- (Patins visibles sur les pieds des joueurs proches qui en louent.)

local cfg = Config.SkateProp
local attached = {} -- [serverId] = { ped, left, right }
local hash = joaat(cfg.model)

local function loadModel()
    if not IsModelInCdimage(hash) then return false end
    if HasModelLoaded(hash) then return true end
    RequestModel(hash)
    local timeout = GetGameTimer() + 3000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > timeout then return false end
        Wait(0)
    end
    return true
end

local function attachOne(ped, side)
    local s = cfg[side]
    local c = GetEntityCoords(ped)
    local obj = CreateObject(hash, c.x, c.y, c.z - 2.0, false, false, false)
    if obj == 0 then return nil end
    SetEntityCollision(obj, false, false)
    SetEntityCompletelyDisableCollision(obj, false, false)
    AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, s.bone),
        s.offset.x, s.offset.y, s.offset.z, s.rotation.x, s.rotation.y, s.rotation.z,
        false, false, false, false, 2, true)
    return obj
end

local function detach(id)
    local a = attached[id]
    if not a then return end
    for _, obj in ipairs({ a.left, a.right }) do
        if obj and DoesEntityExist(obj) then DeleteEntity(obj) end
    end
    attached[id] = nil
end

local function attach(id, ped)
    detach(id)
    if not loadModel() then return end
    attached[id] = { ped = ped, left = attachOne(ped, 'left'), right = attachOne(ped, 'right') }
end

CreateThread(function()
    while true do
        local me = PlayerPedId()
        local myPos = GetEntityCoords(me)
        local seen = {}
        for _, player in ipairs(GetActivePlayers()) do
            local id = GetPlayerServerId(player)
            local ped = GetPlayerPed(player)
            local wants = Player(id).state.pop_iceskate
                and #(GetEntityCoords(ped) - myPos) < cfg.ShowDistance
            if wants then
                seen[id] = true
                local a = attached[id]
                if not a or a.ped ~= ped or not DoesEntityExist(a.left or 0) then attach(id, ped) end
            end
        end
        for id in pairs(attached) do
            if not seen[id] then detach(id) end
        end
        if next(attached) == nil and HasModelLoaded(hash) then SetModelAsNoLongerNeeded(hash) end
        Wait(1000)
    end
end)

--- Re-attach everything (used by the tuning command).
function Ice.RefreshSkates()
    for id, a in pairs(attached) do attach(id, a.ped) end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(attached) do detach(id) end
end)
