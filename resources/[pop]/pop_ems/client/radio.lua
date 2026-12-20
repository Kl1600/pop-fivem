-- pop_ems : radio EMS (pma-voice, si lancé) et statut d'unité. Canal rejoint à la prise de service,
-- quitté à la fin. Liste des unités reçue du serveur (pop_ems:client:units), boîtier NUI 'radio'
-- ouvert par la touche de statut. Aucun thread.

local VALID_STATUS = { available = true, busy = true, ['break'] = true }

local units = {}

local function radioCfg()
    return type(Config.Radio) == 'table' and Config.Radio or {}
end

local function pmaStarted()
    return GetResourceState('pma-voice') == 'started'
end

local function channel()
    local cfg = radioCfg()
    if cfg.enabled ~= true or not pmaStarted() then return nil end
    return tonumber(cfg.channel)
end

local function myStatus()
    if not Ems.onDuty then return nil end
    local s = LocalPlayer.state.popEmsStatus
    return VALID_STATUS[s] and s or nil
end

local function panelData()
    return { channel = channel(), status = myStatus() or 'available', units = units }
end

local function setUnits(list)
    units = {}
    if type(list) ~= 'table' then return end
    for _, u in ipairs(list) do
        if type(u) == 'table' then
            units[#units + 1] = {
                name = tostring(u.name or ''),
                status = VALID_STATUS[u.status] and u.status or 'available',
                station = tostring(u.station or ''),
                mine = u.mine == true,
            }
        end
    end
end

RegisterNetEvent('pop_ems:client:units', function(list)
    if not Ems.onDuty then return end
    setUnits(list)
    Ems.UpdatePanel('radio', panelData())
end)

------------------------------------------------------------------------
-- pma-voice
------------------------------------------------------------------------

local function joinRadio()
    local ch = channel()
    if not ch then return end
    local ok = pcall(function()
        exports['pma-voice']:setVoiceProperty('radioEnabled', true)
        exports['pma-voice']:setRadioChannel(ch)
    end)
    if not ok then return end
    Ems.Sound('squelch')
    Bridge.Notify(L('radio_joined', ch), 'info')
end

local function leaveRadio()
    local ch = tonumber(radioCfg().channel)
    if not ch or not pmaStarted() then return end
    -- radioEnabled n'est pas touché : il peut appartenir à un autre script radio.
    if LocalPlayer.state.radioChannel == ch then
        pcall(function() exports['pma-voice']:setRadioChannel(0) end)
    end
end

Ems.OnDuty(function(state)
    if state then
        CreateThread(function()
            local ok, list = Callback.Await('pop_ems:getUnits')
            if ok == true and Ems.onDuty then setUnits(list) end
            joinRadio()
        end)
    else
        Ems.ClosePanel('radio')
        units = {}
        leaveRadio()
    end
end)

------------------------------------------------------------------------
-- Boîtier radio (touche de statut)
------------------------------------------------------------------------

RegisterCommand('pop_ems_status', function()
    if not Ems.onDuty then return end
    if Ems.PanelOpen() == 'radio' then return Ems.ClosePanel('radio') end
    Ems.OpenPanel('radio', panelData())
end, false)
RegisterKeyMapping('pop_ems_status', L('keymap_status'), 'keyboard', radioCfg().statusKey or 'F7')

RegisterNUICallback('setStatus', function(body, cb)
    local status = type(body) == 'table' and body.status or nil
    if not VALID_STATUS[status] or not Ems.onDuty then return cb({ ok = false }) end
    CreateThread(function()
        local ok, data, extra = Ems.Request('pop_ems:setStatus', status)
        if not ok then
            Ems.NotifyError(data, extra)
            return cb({ ok = false, status = myStatus() })
        end
        local newStatus = VALID_STATUS[data] and data or status
        Ems.Sound('squelch')
        Bridge.Notify(L('status_set', L('status_' .. newStatus)), 'success')
        cb({ ok = true, status = newStatus })
    end)
end)

exports('getStatus', function() return myStatus() end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if Ems.onDuty then leaveRadio() end
end)
