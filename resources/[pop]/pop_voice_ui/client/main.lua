-- Voice activity bar: /voice-ui shows or hides the bar, which follows the mic (MumbleIsPlayerTalking).
-- Works with any voice chat based on Mumble (pma-voice, etc.), no framework needed.
-- (Barre d'activité vocale : /voice-ui affiche ou cache la barre, qui suit le micro.)

local uiVisible = false

local function SetUIVisible(visible)
    uiVisible = visible
    if visible then
        -- Texts in the server language (textes dans la langue du serveur)
        SendNUIMessage({ action = 'locale', data = GetLocaleTable() })
    end
    SendNUIMessage({
        action = visible and 'show' or 'hide'
    })
    if Config.Debug then print(('[pop_voice_ui] bar %s'):format(visible and 'shown' or 'hidden')) end
end

RegisterCommand(Config.Command, function()
    SetUIVisible(not uiVisible)
end)

TriggerEvent('chat:addSuggestion', '/' .. Config.Command, L('command_help'))

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then
        TriggerEvent('chat:removeSuggestion', '/' .. Config.Command)
    end
end)

CreateThread(function()
    local playerId = PlayerId()
    local wasTalking = false
    while true do
        if uiVisible then
            local isTalking = MumbleIsPlayerTalking(playerId) == true -- booléen, pas 1

            if isTalking then
                -- Simulate volume for the "débit vocal" look
                -- Native volume detection in FiveM is complex without submix monitoring,
                -- so we simulate a flow between 60% and 100% when talking is detected.
                SendNUIMessage({
                    action = 'voiceLevel',
                    volume = Config.VolumeMin + (math.random() * Config.VolumeRange)
                })
            elseif wasTalking then
                -- Silence: one message is enough (un seul message suffit)
                SendNUIMessage({
                    action = 'voiceLevel',
                    volume = 0.0
                })
            end
            wasTalking = isTalking

            Wait(Config.ActiveInterval) -- 20 FPS UI update for smooth bar
        else
            wasTalking = false
            Wait(Config.IdleInterval)
        end
    end
end)
