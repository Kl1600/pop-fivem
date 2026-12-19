-- POP Notepad, client : ouvre l'interface, joue l'animation d'écriture, relaie au serveur.

local isOpen = false

local function stopAnim()
    if Config.WriteScenario then ClearPedTasks(PlayerPedId()) end
end

local function close(notifyServer)
    if not isOpen then return end
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'hide' })
    stopAnim()
    if notifyServer then TriggerServerEvent('pop_notepad:server:closed') end
end

local function show(payload)
    isOpen = true
    SendNUIMessage(payload)
    SetNuiFocus(true, true)
end

RegisterNetEvent('pop_notepad:client:open', function(data)
    if isOpen or type(data) ~= 'table' then return end
    if Config.WriteScenario and not IsPedInAnyVehicle(PlayerPedId(), false) then
        TaskStartScenarioInPlace(PlayerPedId(), Config.WriteScenario, 0, true)
    end
    show({
        action = 'write',
        mode = data.mode == 'printer' and 'printer' or 'notepad',
        paper = tonumber(data.paper) or 0,
        maxCopies = tonumber(data.maxCopies) or 1,
        maxTitle = Config.MaxTitle,
        maxText = Config.MaxText,
    })
end)

RegisterNetEvent('pop_notepad:client:read', function(doc)
    if isOpen or type(doc) ~= 'table' then return end
    show({ action = 'read', doc = doc })
end)

RegisterNUICallback('submit', function(data, cb)
    local ok, reason, arg = Callback.Await('pop_notepad:write', {
        title = data and data.title, text = data and data.text, copies = data and data.copies,
    })
    if ok then
        Bridge.Notify(L(reason, arg), 'success')
        close(false)
    else
        Bridge.Notify(L(reason or 'error', arg), 'error')
    end
    cb({ ok = ok == true })
end)

Bridge.OnUiClose(function()
    -- Échap ou bouton Fermer : le focus est déjà rendu par le bridge
    if not isOpen then return end
    isOpen = false
    SendNUIMessage({ action = 'hide' })
    stopAnim()
    TriggerServerEvent('pop_notepad:server:closed')
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then close(false) end
end)
