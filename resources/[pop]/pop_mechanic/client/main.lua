-- luacheck: globals Mech
-- pop_mechanic client : état, blips, points service + comptoir, helpers partagés.

Mech = { isMechanic = false, onDuty = false, vehicle = nil, quote = nil, invoice = nil, busy = false, tablet = false }

local RES = GetCurrentResourceName()

-- Os des roues 0 à 5 (moto : 0 = wheel_lf, 4 = wheel_lr, mêmes noms).
Mech.WHEEL_BONES = { [0] = 'wheel_lf', 'wheel_rf', 'wheel_lm', 'wheel_rm', 'wheel_lr', 'wheel_rr' }

-- Ordre des options du comptoir.
local PART_ORDER = { 'engine', 'body', 'tyre', 'tank', 'battery' }

local PROGRESS_OPTS = { canCancel = true, disableMovement = true, disableCombat = true }
Mech.PROGRESS_OPTS = PROGRESS_OPTS

local blips = {}

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

--- Notifie un échec renvoyé par le serveur (clé de locale, argument facultatif).
function Mech.Error(key, arg)
    key = type(key) == 'string' and key or 'error'
    if arg ~= nil then
        Bridge.Notify(L(key, arg), 'error')
    else
        Bridge.Notify(L(key), 'error')
    end
end

--- Libellé traduit d'une roue (règle commune avec la NUI).
function Mech.WheelLabel(wheel, wheels)
    if wheels == 2 then
        return L(wheel == 0 and 'wheel_front' or 'wheel_rear')
    end
    return L('wheel_' .. tostring(wheel))
end

--- Demande le contrôle réseau d'une entité, `timeout` ms au plus. Vrai si obtenu.
function Mech.RequestControl(entity, timeout)
    if NetworkHasControlOfEntity(entity) then return true end
    NetworkRequestControlOfEntity(entity)
    local limit = GetGameTimer() + (timeout or 500)
    while not NetworkHasControlOfEntity(entity) and GetGameTimer() < limit do
        Wait(50)
        if not DoesEntityExist(entity) then return false end
        NetworkRequestControlOfEntity(entity)
    end
    return NetworkHasControlOfEntity(entity)
end

------------------------------------------------------------------------
-- Service
------------------------------------------------------------------------

--- Applique l'état de service : boucle véhicule, tablette.
local function applyDuty(onDuty)
    Mech.onDuty = onDuty == true
    if not Mech.onDuty and Mech.tablet and Mech.CloseTablet then Mech.CloseTablet() end
    if Mech.UpdateVehicleLoop then Mech.UpdateVehicleLoop() end
end

local function refreshState()
    local state = Callback.Await('pop_mechanic:getState')
    if type(state) ~= 'table' then return end
    Mech.isMechanic = state.isMechanic == true
    if Config.Duty then
        applyDuty(state.onDuty == true)
    else
        applyDuty(Mech.isMechanic)
    end
end

Bridge.OnPlayerLoaded(refreshState)
Bridge.OnJobUpdate(refreshState)

RegisterNetEvent('pop_mechanic:client:setDuty', function(onDuty)
    onDuty = onDuty == true
    if onDuty then Mech.isMechanic = true end
    applyDuty(onDuty)
    Bridge.Notify(L(onDuty and 'duty_on' or 'duty_off'), onDuty and 'success' or 'info')
end)

local function selectDuty(index)
    if Mech.busy or Bridge.IsBusy() then return end
    Mech.busy = true
    Mech.Gesture.Play('duty')
    local done = Bridge.Progress(L('progress_duty'), Mech.Gesture.Duration('duty'), PROGRESS_OPTS)
    Mech.Gesture.Stop(false)
    if done then
        local ok, key, arg = Callback.Await('pop_mechanic:toggleDuty', index)
        if ok == nil then
            Mech.Error('error')
        elseif not ok then
            Mech.Error(key, arg)
        end
        -- Succès : la notification vient de pop_mechanic:client:setDuty.
    end
    Mech.busy = false
end

------------------------------------------------------------------------
-- Comptoir
------------------------------------------------------------------------

local function selectPart(index, key)
    if Mech.busy or Bridge.IsBusy() then return end
    local r = Config.Repairs[key]
    if not r then return end
    Mech.busy = true
    Mech.Gesture.Play('counter')
    local done = Bridge.Progress(L('progress_buy'), Mech.Gesture.Duration('counter'), PROGRESS_OPTS)
    Mech.Gesture.Stop(false)
    if done then
        local ok, reason, arg = Callback.Await('pop_mechanic:buyPart', index, key)
        if ok then
            Bridge.Notify(L('part_bought', r.label), 'success')
        else
            Mech.Error(reason, arg)
        end
    end
    Mech.busy = false
end

------------------------------------------------------------------------
-- Zones et blips (créés une fois ; canInteract masque, coût nul)
------------------------------------------------------------------------

local function dutyOptions(index)
    return {
        {
            label = L('target_duty_on'), icon = 'fas fa-clipboard-check', distance = 2.0,
            canInteract = function() return Mech.isMechanic and not Mech.onDuty and not Mech.busy end,
            onSelect = function() CreateThread(function() selectDuty(index) end) end,
        },
        {
            label = L('target_duty_off'), icon = 'fas fa-clipboard-check', distance = 2.0,
            canInteract = function() return Mech.isMechanic and Mech.onDuty and not Mech.busy end,
            onSelect = function() CreateThread(function() selectDuty(index) end) end,
        },
    }
end

local function partOptions(index)
    local options = {}
    for _, key in ipairs(PART_ORDER) do
        local r = Config.Repairs[key]
        if r then
            options[#options + 1] = {
                label = L('target_buy_part', r.label, L('price', r.partPrice)), icon = 'fas fa-box', distance = 2.0,
                canInteract = function() return Mech.onDuty and not Mech.busy end,
                onSelect = function() CreateThread(function() selectPart(index, key) end) end,
            }
        end
    end
    return options
end

local function createBlip(g)
    local b = AddBlipForCoord(g.center.x, g.center.y, g.center.z)
    SetBlipSprite(b, g.blip.sprite or 446)
    SetBlipColour(b, g.blip.color or 3)
    SetBlipScale(b, g.blip.scale or 0.7)
    SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(g.label)
    EndTextCommandSetBlipName(b)
    return b
end

CreateThread(function()
    for i, g in ipairs(Config.Garages) do
        if g.blip then blips[#blips + 1] = createBlip(g) end
        if g.duty and Config.Duty then
            Bridge.Target.AddBoxZone(('pop_mechanic_duty_%d'):format(i), g.duty, vec3(1.5, 1.5, 2.0), 0.0, dutyOptions(i))
        end
        if g.parts then
            Bridge.Target.AddBoxZone(('pop_mechanic_parts_%d'):format(i), g.parts, vec3(1.5, 1.5, 2.0), 0.0, partOptions(i))
        end
    end
end)

exports('IsOnDuty', function() return Mech.onDuty end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, b in ipairs(blips) do
        if DoesBlipExist(b) then RemoveBlip(b) end
    end
    blips = {}
end)
