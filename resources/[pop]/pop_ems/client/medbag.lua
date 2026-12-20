-- pop_ems : sac médical. Sortir de l'ambulance (porté en main), poser (touche équipement), reprendre,
-- ouvrir (NUI 'bag' : prendre un objet, stock compté par le serveur), ranger dans l'ambulance.
-- Threads : seulement pendant que je porte le sac (Wait 1000) ou que le panneau est ouvert (Wait 500).

local KEYS = { 'bandage', 'kit', 'defib' }
local VALID_KEY = { bandage = true, kit = true, defib = true }

local vehicleTarget = nil
local bagTarget = nil
local carrying = nil  -- { netId, obj } : sac en main
local openNetId = nil -- sac dont le panneau est ouvert

local VEHICLE_MODELS = {}
for i, v in ipairs(Config.Vehicles) do VEHICLE_MODELS[i] = v.model end

local function cfg()
    return Ems.EquipConfig('bag')
end

local function v3(v)
    return v and vec3(v.x or 0.0, v.y or 0.0, v.z or 0.0) or vec3(0.0, 0.0, 0.0)
end

function Ems.IsCarryingBag()
    return carrying ~= nil
end

------------------------------------------------------------------------
-- Porter / poser
------------------------------------------------------------------------

local function attachToHand(obj)
    local hand = cfg().hand or {}
    local ped = PlayerPedId()
    local pos, rot = v3(hand.pos), v3(hand.rot)
    FreezeEntityPosition(obj, false)
    AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, hand.bone or 57005), pos.x, pos.y, pos.z,
        rot.x, rot.y, rot.z, true, true, false, true, 1, true)
end

-- Pose locale (sans le serveur) : détache et place l'objet devant moi.
local function putDown(obj)
    if not obj or not DoesEntityExist(obj) then return end
    local ped = PlayerPedId()
    if IsEntityAttachedToEntity(obj, ped) then DetachEntity(obj, true, true) end
    local p = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.6, 0.0)
    SetEntityCoords(obj, p.x, p.y, p.z, false, false, false, false)
    PlaceObjectOnGroundProperly(obj)
    FreezeEntityPosition(obj, true)
end

-- Thread Wait(1000) pendant que je porte le sac : objet disparu ou porteur à terre.
local function watchCarry(c)
    CreateThread(function()
        while carrying == c do
            Wait(1000)
            if carrying ~= c then break end
            if not DoesEntityExist(c.obj) then
                carrying = nil
                Ems.Hint(nil, 'equip_drop')
                break
            end
            if IsEntityDead(PlayerPedId()) or Ems.IsLocalDead() then
                carrying = nil
                putDown(c.obj)
                Ems.Hint(nil, 'equip_drop')
                Callback.Await('pop_ems:equipPush', c.netId, false)
                break
            end
        end
    end)
end

local function startCarry(netId, obj)
    if not Ems.RequestControl(obj, 1000) then
        CreateThread(function() Callback.Await('pop_ems:equipPush', netId, false) end)
        return Ems.NotifyError('error')
    end
    attachToHand(obj)
    carrying = { netId = netId, obj = obj }
    Ems.Hint('equip_drop')
    watchCarry(carrying)
end

--- Pose le sac porté (touche équipement). À appeler dans un thread.
function Ems.DropBag()
    local c = carrying
    if not c then return end
    carrying = nil
    Ems.PickupGesture(PlayerPedId(), function() putDown(c.obj) end)
    Ems.Hint(nil, 'equip_drop')
    Callback.Await('pop_ems:equipPush', c.netId, false)
end

local function takeBag(veh)
    if carrying or (Ems.IsPushing and Ems.IsPushing()) then return Bridge.Notify(L('busy'), 'error') end
    local netId, obj = Ems.TakeEquipment('bag', veh)
    if not netId then return end
    if not obj then return end
    local ok, data, extra = Ems.Request('pop_ems:equipPush', netId, true)
    if not ok then return Ems.NotifyError(data, extra) end
    startCarry(netId, obj)
end

local function pickUpBag(obj)
    if carrying or (Ems.IsPushing and Ems.IsPushing()) then return Bridge.Notify(L('busy'), 'error') end
    local netId = NetworkGetNetworkIdFromEntity(obj)
    local ok, data, extra = Ems.Request('pop_ems:equipPush', netId, true)
    if not ok then return Ems.NotifyError(data, extra) end
    Ems.PickupGesture(PlayerPedId(), function()
        if DoesEntityExist(obj) then startCarry(netId, obj) end
    end)
end

local function storeBag(obj)
    local veh = Ems.NearestAmbulance(GetEntityCoords(obj), Config.Distances.vehicle)
    if not veh then return Bridge.Notify(L('no_vehicle'), 'error') end
    Ems.SetRearDoors(veh, true)
    local ok, data, extra = Ems.Request('pop_ems:equipStore', NetworkGetNetworkIdFromEntity(obj),
        NetworkGetNetworkIdFromEntity(veh))
    CreateThread(function()
        Wait(ok and 1500 or 0)
        Ems.SetRearDoors(veh, false)
    end)
    Ems.ResetOwnEquipment()
    if not ok then return Ems.NotifyError(data, extra) end
    Bridge.Notify(L('equip_stored'), 'success')
end

------------------------------------------------------------------------
-- Ouvrir (NUI 'bag')
------------------------------------------------------------------------

-- Seulement les objets activés (Config.Items[key] ~= false).
local function filtered(stock)
    local out = {}
    for _, key in ipairs(KEYS) do
        if Config.Items[key] ~= false then out[key] = tonumber(type(stock) == 'table' and stock[key]) or 0 end
    end
    return out
end

local function openBag(obj)
    local netId = NetworkGetNetworkIdFromEntity(obj)
    local ok, stock, extra = Ems.Request('pop_ems:bagOpen', netId)
    if not ok then return Ems.NotifyError(stock, extra) end
    openNetId = netId
    Ems.OpenPanel('bag', { stock = filtered(stock), max = filtered(cfg().stock) })
    Ems.Sound('zip')
    local maxDist = Config.Distances.interact + 1.0
    Ems.WatchPanel('bag', function()
        local bag = Ems.EntityFromNet(openNetId)
        return bag ~= nil and #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(bag)) <= maxDist
    end)
end

Ems.OnPanelClosed('bag', function()
    openNetId = nil
end)

RegisterNUICallback('bagTake', function(body, cb)
    local key = type(body) == 'table' and body.key or nil
    local netId = openNetId
    if not VALID_KEY[key] or not netId or Config.Items[key] == false then return cb({ ok = false }) end
    CreateThread(function()
        local ok, stock, extra = Ems.Request('pop_ems:bagTake', netId, key)
        if not ok then
            Ems.NotifyError(stock, extra)
            return cb({ ok = false })
        end
        Bridge.Notify(L('bag_took', L('item_' .. key)), 'success')
        Ems.Sound('zip')
        cb({ ok = true, stock = filtered(stock) })
    end)
end)

------------------------------------------------------------------------
-- Targets (en service seulement)
------------------------------------------------------------------------

local function bagState(obj)
    if not Ems.onDuty then return nil end
    local s = Ems.EquipState(obj)
    return s and s.kind == 'bag' and s or nil
end

local function addTargets()
    if vehicleTarget or not Ems.EquipEnabled('bag') then return end
    vehicleTarget = Bridge.Target.AddModel(VEHICLE_MODELS, {
        {
            label = L('target_take_bag'), icon = 'fas fa-briefcase-medical', distance = Config.Distances.vehicle,
            canInteract = function(veh)
                return Ems.onDuty and veh ~= nil and NetworkGetEntityIsNetworked(veh)
                    and Entity(veh).state.popEmsService == true and Ems.ItemsRequired()
                    and not carrying and Ems.OwnEquipment('bag') == nil
            end,
            onSelect = function(veh) CreateThread(function() takeBag(veh) end) end,
        },
    })

    local reach = Config.Distances.interact
    bagTarget = Bridge.Target.AddModel(Ems.EquipModels('bag'), {
        {
            label = L('target_bag_open'), icon = 'fas fa-box-open', distance = reach,
            canInteract = function(obj)
                local s = bagState(obj)
                return s ~= nil and s.pusher == nil and Ems.ItemsRequired()
            end,
            onSelect = function(obj) CreateThread(function() openBag(obj) end) end,
        },
        {
            label = L('target_bag_carry'), icon = 'fas fa-hand', distance = reach,
            canInteract = function(obj)
                local s = bagState(obj)
                return s ~= nil and s.owner == Ems.MyId() and s.pusher == nil and not carrying
            end,
            onSelect = function(obj) CreateThread(function() pickUpBag(obj) end) end,
        },
        {
            label = L('target_store'), icon = 'fas fa-box-archive', distance = reach,
            canInteract = function(obj)
                local s = bagState(obj)
                return s ~= nil and s.owner == Ems.MyId() and s.pusher == nil
                    and Ems.NearestAmbulance(GetEntityCoords(obj), Config.Distances.vehicle) ~= nil
            end,
            onSelect = function(obj) CreateThread(function() storeBag(obj) end) end,
        },
    })
end

local function removeTargets()
    if vehicleTarget then Bridge.Target.Remove(vehicleTarget) end
    if bagTarget then Bridge.Target.Remove(bagTarget) end
    vehicleTarget, bagTarget = nil, nil
end

Ems.OnDuty(function(state)
    if state then
        addTargets()
    else
        removeTargets()
        -- Le serveur supprime le sac : on le lâche seulement côté local.
        local c = carrying
        carrying = nil
        if c and DoesEntityExist(c.obj) and IsEntityAttachedToEntity(c.obj, PlayerPedId()) then
            DetachEntity(c.obj, true, true)
        end
        Ems.Hint(nil, 'equip_drop')
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    local c = carrying
    carrying = nil
    if c and DoesEntityExist(c.obj) and IsEntityAttachedToEntity(c.obj, PlayerPedId()) then
        DetachEntity(c.obj, true, true)
    end
end)
