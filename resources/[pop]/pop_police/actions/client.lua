-- POP Police : actions de terrain, côté client (ALT + clic, formulaires, prison, objets, herses).

local ESX = exports['es_extended']:getSharedObject()
local actOpen = false

local function notify(msg, kind)
    if GetResourceState('pop_notify') == 'started' then
        pcall(function() exports.pop_notify:ShowNotify({ message = msg, type = kind or 'info', duration = 5000 }) end)
    else
        ESX.ShowNotification(msg)
    end
end
RegisterNetEvent('pop_police:act:notify', notify)

local function targetId(entity)
    return GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))
end

local function openAct(payload)
    actOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage(payload)
end

local function closeAct()
    if not actOpen then return end
    actOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'act:hide' })
end

RegisterNUICallback('act:close', function(_, cb) closeAct() cb('ok') end)

------------------------------------------------------------------------
-- ALT + clic sur un joueur
------------------------------------------------------------------------
CreateThread(function()
    while GetResourceState('ox_target') ~= 'started' do Wait(1000) end
    exports.ox_target:addGlobalPlayer({
        {
            name = 'pop_police:identity', icon = 'fas fa-id-card', label = 'Vérifier l’identité',
            groups = Config.LawJobs, distance = Config.ActionDistance,
            onSelect = function(data) TriggerServerEvent('pop_police:act:identity', targetId(data.entity)) end,
        },
        {
            name = 'pop_police:fine', icon = 'fas fa-file-invoice', label = 'Mettre une amende',
            groups = Config.LawJobs, distance = Config.ActionDistance,
            onSelect = function(data) TriggerServerEvent('pop_police:act:fineOpen', targetId(data.entity)) end,
        },
        {
            name = 'pop_police:jail', icon = 'fas fa-building-lock', label = 'Envoyer en prison',
            groups = Config.LawJobs, distance = Config.ActionDistance,
            canInteract = function(entity) return Player(targetId(entity)).state.handcuffed == true end,
            onSelect = function(data)
                openAct({ action = 'act:jailForm', target = targetId(data.entity), max = Config.Jail.maxMinutes })
            end,
        },
        {
            name = 'pop_police:breath', icon = 'fas fa-wine-bottle', label = 'Éthylotest',
            groups = Config.LawJobs, distance = Config.ActionDistance,
            onSelect = function(data)
                local tid = targetId(data.entity)
                TaskStartScenarioInPlace(PlayerPedId(), 'CODE_HUMAN_MEDIC_TIME_OF_DEATH', 0, true)
                Wait(Config.Breathalyzer.duration)
                ClearPedTasks(PlayerPedId())
                TriggerServerEvent('pop_police:act:breath', tid)
            end,
        },
    })
    -- Ramasser un objet posé par la police
    local models = {}
    for _, o in ipairs(Config.Objects) do models[#models + 1] = o.model end
    exports.ox_target:addModel(models, {
        {
            name = 'pop_police:pickup', icon = 'fas fa-hand', label = 'Ramasser',
            groups = Config.LawJobs, distance = 2.5,
            canInteract = function(entity) return Entity(entity).state.popPoliceObject ~= nil end,
            onSelect = function(data) TriggerServerEvent('pop_police:obj:remove', NetworkGetNetworkIdFromEntity(data.entity)) end,
        },
    })
end)

RegisterNetEvent('pop_police:act:identityResult', function(d)
    openAct({ action = 'act:identity', data = d })
end)

RegisterNetEvent('pop_police:act:fineForm', function(d)
    openAct({ action = 'act:fineForm', data = d })
end)

RegisterNUICallback('act:fineSubmit', function(data, cb)
    if type(data) == 'table' and type(data.ids) == 'table' then
        TriggerServerEvent('pop_police:act:fine', tonumber(data.target), data.ids, data.note)
    end
    closeAct()
    cb('ok')
end)

RegisterNUICallback('act:jailSubmit', function(data, cb)
    if type(data) == 'table' then
        TriggerServerEvent('pop_police:act:jail', tonumber(data.target), tonumber(data.minutes), data.reason)
    end
    closeAct()
    cb('ok')
end)

RegisterNetEvent('pop_police:act:breathResult', function(d)
    openAct({ action = 'act:breath', data = d })
end)

RegisterNetEvent('pop_police:act:fineReceived', function(d)
    SendNUIMessage({ action = 'act:fineReceived', data = d })
end)

------------------------------------------------------------------------
-- Prison
------------------------------------------------------------------------
local jail = nil -- { seconds, reason, officer }

local function tp(v)
    local ped = PlayerPedId()
    DoScreenFadeOut(400)
    Wait(450)
    SetEntityCoords(ped, v.x, v.y, v.z, false, false, false, false)
    SetEntityHeading(ped, v.w)
    Wait(300)
    DoScreenFadeIn(500)
end

local function sendJail()
    if not jail then return end
    local tasks = {}
    for i, t in ipairs(Config.Jail.tasks) do tasks[i] = { label = t.label, minutes = math.floor(t.seconds / 60) } end
    SendNUIMessage({ action = 'jail:show', seconds = jail.seconds, reason = jail.reason, officer = jail.officer, tasks = tasks })
end

RegisterNetEvent('pop_police:jail:start', function(d)
    jail = { seconds = d.seconds, reason = d.reason, officer = d.officer, busy = false }
    tp(Config.Jail.cell)
    sendJail()
    CreateThread(function()
        while jail do
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            if #(pos - Config.Jail.center) > Config.Jail.radius then
                tp(Config.Jail.cell)
                notify('Tu ne peux pas quitter la prison.', 'error')
            end
            local wait = 1000
            if not jail.busy then
                for i, t in ipairs(Config.Jail.tasks) do
                    local dist = #(pos - t.coords)
                    if dist < 15.0 then wait = 0 end
                    if dist < 1.6 then
                        BeginTextCommandDisplayHelp('STRING')
                        AddTextComponentSubstringPlayerName(('~INPUT_CONTEXT~ %s'):format(t.label))
                        EndTextCommandDisplayHelp(0, false, false, -1)
                        if IsControlJustReleased(0, 38) then
                            jail.busy = true
                            TaskStartScenarioInPlace(ped, t.scenario, 0, true)
                            Wait(t.duration)
                            ClearPedTasks(ped)
                            if jail then
                                jail.busy = false
                                TriggerServerEvent('pop_police:jail:task', i)
                            end
                        end
                    end
                end
            end
            Wait(wait)
        end
    end)
end)

RegisterNetEvent('pop_police:jail:update', function(seconds)
    if not jail then return end
    jail.seconds = seconds
    SendNUIMessage({ action = 'jail:update', seconds = seconds })
end)

RegisterNetEvent('pop_police:jail:release', function()
    if not jail then return end
    jail = nil
    SendNUIMessage({ action = 'jail:hide' })
    tp(Config.Jail.release)
    notify('Tu as purgé ta peine. Tu es libre.', 'success')
end)

------------------------------------------------------------------------
-- Objets : choix, aperçu, pose
------------------------------------------------------------------------
local placing = false

local function isLaw()
    local pd = ESX.GetPlayerData()
    if not pd or not pd.job then return false end
    for _, j in ipairs(Config.LawJobs) do if pd.job.name == j then return true end end
    return false
end

local function place(o)
    if placing then return end
    placing = true
    local hash = GetHashKey(o.model)
    RequestModel(hash)
    local t = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(50) end
    if not HasModelLoaded(hash) then placing = false return end
    local ped = PlayerPedId()
    local ghost = CreateObject(hash, GetEntityCoords(ped), false, false, false)
    SetEntityAlpha(ghost, 160, false)
    SetEntityCollision(ghost, false, false)
    local heading = GetEntityHeading(ped)
    SendNUIMessage({ action = 'obj:hint', show = true })
    while placing do
        Wait(0)
        local fwd = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.6, 0.0)
        local ok, z = GetGroundZFor_3dCoord(fwd.x, fwd.y, fwd.z + 1.0, false)
        local pos = vector3(fwd.x, fwd.y, ok and z or fwd.z - 1.0)
        SetEntityCoords(ghost, pos.x, pos.y, pos.z, false, false, false, false)
        SetEntityHeading(ghost, heading)
        DisableControlAction(0, 14, true) DisableControlAction(0, 15, true) DisableControlAction(0, 24, true)
        if IsDisabledControlPressed(0, 14) then heading = heading - 3.0 end
        if IsDisabledControlPressed(0, 15) then heading = heading + 3.0 end
        if IsControlJustReleased(0, 38) then
            TriggerServerEvent('pop_police:obj:place', o.id, pos, heading)
            placing = false
        elseif IsControlJustReleased(0, 73) or IsControlJustReleased(0, 177) then
            placing = false
        end
    end
    DeleteEntity(ghost)
    SetModelAsNoLongerNeeded(hash)
    SendNUIMessage({ action = 'obj:hint', show = false })
end

RegisterCommand('police_objets', function()
    if not isLaw() or placing or IsPedInAnyVehicle(PlayerPedId(), false) then return end
    local list = {}
    for _, o in ipairs(Config.Objects) do list[#list + 1] = { id = o.id, label = o.label } end
    openAct({ action = 'obj:menu', list = list })
end, false)
RegisterKeyMapping('police_objets', 'Police : poser un objet', 'keyboard', Config.ObjectsKey)

RegisterNUICallback('obj:pick', function(data, cb)
    closeAct()
    cb('ok')
    for _, o in ipairs(Config.Objects) do
        if data and o.id == data.id then CreateThread(function() place(o) end) return end
    end
end)

------------------------------------------------------------------------
-- Herses : seul le conducteur vérifie, et seulement en véhicule
------------------------------------------------------------------------
local spikeModels = {}
for _, o in ipairs(Config.Objects) do if o.spike then spikeModels[#spikeModels + 1] = GetHashKey(o.model) end end

CreateThread(function()
    if #spikeModels == 0 then return end
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
            local pos = GetEntityCoords(veh)
            for _, h in ipairs(spikeModels) do
                local obj = GetClosestObjectOfType(pos.x, pos.y, pos.z, 3.0, h, false, false, false)
                if obj ~= 0 then
                    for _, w in ipairs({ 0, 1, 4, 5 }) do
                        if not IsVehicleTyreBurst(veh, w, false) then SetVehicleTyreBurst(veh, w, false, 1000.0) end
                    end
                end
            end
            Wait(150)
        else
            Wait(1000)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    placing = false
    if actOpen then SetNuiFocus(false, false) end
end)
