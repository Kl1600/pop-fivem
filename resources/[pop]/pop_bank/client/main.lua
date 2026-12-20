-- Blips, zones des agences, distributeurs (geste de la carte), ouverture / fermeture de la NUI.
-- Aucune boucle au repos : les cibles passent par le bridge, la surveillance de distance
-- (500 ms) ne tourne que pendant que la NUI banque est ouverte.

Bank = {
    ui = nil,       -- nil | 'bank' | 'cheque'
    session = nil,  -- { kind = 'bank' | 'atm', anchor = vector3 }
}

local ATM_ENTER = 'amb@prop_human_atm@male@enter'
local ATM_IDLE = 'amb@prop_human_atm@male@idle_a'
local ATM_EXIT = 'amb@prop_human_atm@male@exit'

--- Montant affiché : devise + séparateur de milliers (espace fine en fr, virgule sinon), comme le serveur.
function Bank.Money(n)
    n = math.floor(tonumber(n) or 0)
    local sep = L('date_locale') == 'fr-FR' and '\u{202F}' or ','
    local out = tostring(math.abs(n)):reverse():gsub('(%d%d%d)', '%1' .. sep:reverse()):reverse()
    if out:sub(1, #sep) == sep then out = out:sub(#sep + 1) end
    return (n < 0 and '-' or '') .. Config.Currency .. out
end

--- Notifie un refus du serveur : err = clé de locale, args = arguments de la clé.
function Bank.NotifyError(err, args)
    Bridge.Notify(L(err or 'error', table.unpack(type(args) == 'table' and args or {})), 'error')
end

------------------------------------------------------------------------
-- Animations du distributeur
------------------------------------------------------------------------

local function loadDict(dict)
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < timeout do Wait(0) end
    return HasAnimDictLoaded(dict)
end

local function atmIdle()
    if loadDict(ATM_IDLE) then
        TaskPlayAnim(PlayerPedId(), ATM_IDLE, 'idle_a', 3.0, 3.0, -1, 1, 0.0, false, false, false)
    end
end

local function atmExit()
    CreateThread(function()
        local ped = PlayerPedId()
        if loadDict(ATM_EXIT) then
            TaskPlayAnim(ped, ATM_EXIT, 'exit', 3.0, 3.0, -1, 0, 0.0, false, false, false)
            Wait(1500)
        end
        ClearPedTasks(ped)
        RemoveAnimDict(ATM_IDLE)
        RemoveAnimDict(ATM_EXIT)
    end)
end

------------------------------------------------------------------------
-- Ouverture / fermeture
------------------------------------------------------------------------

local function watch()
    CreateThread(function()
        while Bank.ui == 'bank' and Bank.session do
            Wait(500)
            local s = Bank.session
            if Bank.ui ~= 'bank' or not s then break end
            local ped = PlayerPedId()
            local max = s.kind == 'bank' and Config.UseDistance + 2.0 or Config.Atm.Distance + 1.0
            if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) or #(GetEntityCoords(ped) - s.anchor) > max then
                Bank.Close()
            end
        end
    end)
end

local function show(state, anchor)
    Bank.ui = 'bank'
    Bank.session = { kind = state.kind, anchor = anchor }
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', state = state })
    watch()
end

--- Ferme l'interface ouverte (banque ou chèque) et rend le focus.
function Bank.Close()
    local ui, s = Bank.ui, Bank.session
    if not ui then return end
    Bank.ui, Bank.session = nil, nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if ui == 'bank' then
        Callback.Trigger('pop_bank:close', function() end)
        if s and s.kind == 'atm' then atmExit() end
    end
end

Bridge.OnUiClose(function() Bank.Close() end)

local function openBank(bank)
    if Bank.ui or Bridge.IsBusy() then return end
    local ok, state, args = Callback.Await('pop_bank:open', 'bank', bank.id)
    if ok ~= true then return Bank.NotifyError(state, args) end
    show(state, bank.coords)
end

-- Coffre : la session d'agence est ouverte le temps de la demande (le serveur l'exige), puis refermée.
local function openSafe(bank, scope)
    if Bank.ui or Bridge.IsBusy() then return end
    local ok, err, args = Callback.Await('pop_bank:open', 'bank', bank.id)
    if ok == true then
        ok, err, args = Callback.Await('pop_bank:openSafe', scope)
        Callback.Trigger('pop_bank:close', function() end)
    end
    if ok ~= true then Bank.NotifyError(err, args) end
end

local function useAtm(entity)
    if Bank.ui or Bridge.IsBusy() or not entity or not DoesEntityExist(entity) then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return end
    TaskTurnPedToFaceEntity(ped, entity, 600)
    Wait(600)
    local done = Bridge.Progress(L('progress_card'), 1500, {
        canCancel = true, disableMovement = true,
        anim = { dict = ATM_ENTER, clip = 'enter' },
    })
    if not done then return end
    atmIdle()
    local c = GetEntityCoords(entity)
    local ok, state, args = Callback.Await('pop_bank:open', 'atm', nil, { x = c.x, y = c.y, z = c.z, model = GetEntityModel(entity) })
    if ok ~= true then
        Bank.NotifyError(state, args)
        return atmExit()
    end
    show(state, c)
end

-- Rafraîchit l'état affiché (virement reçu pendant que la NUI est ouverte).
function Bank.Refresh()
    if Bank.ui ~= 'bank' then return end
    Callback.Trigger('pop_bank:state', function(ok, state)
        if ok == true and Bank.ui == 'bank' then SendNUIMessage({ action = 'state', state = state }) end
    end)
end

------------------------------------------------------------------------
-- Événements serveur
------------------------------------------------------------------------

RegisterNetEvent('pop_bank:client:received', function(amount, from)
    Bridge.Notify(L('transfer_received', Bank.Money(amount), tostring(from or '')), 'success')
    Bank.Refresh()
end)

-- Coffre validé par le serveur (id calculé côté serveur).
RegisterNetEvent('pop_bank:client:openSafe', function(chestId, label, slots, maxWeight)
    if GetResourceState('pop_inventory') ~= 'started' then return end
    if type(chestId) ~= 'string' or type(label) ~= 'string' or type(slots) ~= 'number' or type(maxWeight) ~= 'number' then return end
    exports.pop_inventory:OpenStaticChestUI(chestId, label, slots, maxWeight)
end)

------------------------------------------------------------------------
-- Cibles et blips
------------------------------------------------------------------------

-- Affichage seulement : le serveur revérifie toujours (Bank.IsBoss).
local function isBoss()
    local job = Bridge.GetPlayerData().job
    if type(job) ~= 'table' then return false end
    if Bridge.Framework == 'esx' then return job.grade_name == 'boss' end
    return job.isboss == true
end

local function safeAvailable()
    return GetResourceState('pop_inventory') == 'started' and Bridge.Framework == 'esx'
end

local function notOpen() return Bank.ui == nil end

CreateThread(function()
    for _, bank in ipairs(Config.Banks) do
        local blip = AddBlipForCoord(bank.coords.x, bank.coords.y, bank.coords.z)
        SetBlipSprite(blip, Config.Blip.sprite)
        SetBlipColour(blip, Config.Blip.color)
        SetBlipScale(blip, Config.Blip.scale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(bank.label)
        EndTextCommandSetBlipName(blip)

        Bridge.Target.AddBoxZone('pop_bank_' .. bank.id, bank.coords, Config.ZoneSize, bank.heading, {
            {
                label = L('target_bank'), icon = 'fa-solid fa-building-columns',
                canInteract = notOpen,
                onSelect = function() openBank(bank) end,
            },
            {
                label = L('target_safe'), icon = 'fa-solid fa-vault',
                canInteract = function() return notOpen() and safeAvailable() end,
                onSelect = function() openSafe(bank, 'personal') end,
            },
            {
                label = L('target_company_safe'), icon = 'fa-solid fa-briefcase',
                canInteract = function() return notOpen() and safeAvailable() and isBoss() end,
                onSelect = function() openSafe(bank, 'company') end,
            },
        })
    end

    Bridge.Target.AddModel(Config.Atm.Models, {
        {
            label = L('target_atm'), icon = 'fa-solid fa-credit-card', distance = 1.5,
            canInteract = notOpen,
            onSelect = useAtm,
        },
    })
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if Bank.session and Bank.session.kind == 'atm' then ClearPedTasks(PlayerPedId()) end
end)
