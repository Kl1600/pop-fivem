-- pop_bennys, client : point Benny's et touches
-- Prompt 3D via pop_v3dui s'il tourne, sinon texte d'aide natif du jeu.

local bennysUiId = nil

CreateThread(function()
    local inZone = false
    while true do
        local ped  = PlayerPedId()
        local pos  = GetEntityCoords(ped)
        local dist = #(pos - Config.BennysCoords)

        if dist < Config.BennysRadius then
            if not inZone then
                inZone = true
                if GetResourceState('pop_v3dui') == 'started' then
                    if bennysUiId then pcall(function() exports.pop_v3dui:Remove(bennysUiId) end) end
                    local ok, id = pcall(function()
                        return exports.pop_v3dui:Create({
                            coords       = Config.BennysCoords + vector3(0, 0, 1.2),
                            type         = 'prompt',
                            content      = { key = Config.Keys.Interact.label, label = L('prompt_label'), icon = 'fas fa-wrench' },
                            drawDistance = Config.BennysRadius + 2.0,
                        })
                    end)
                    bennysUiId = ok and id or nil
                end
            end
            if not bennysUiId and not Bennys.nuiOpen then
                BeginTextCommandDisplayHelp('STRING')
                AddTextComponentSubstringPlayerName('~INPUT_CONTEXT~ ' .. L('prompt_label'))
                EndTextCommandDisplayHelp(0, false, false, -1)
            end
            -- Touche E (38) pour ouvrir, Backspace/Escape (200) pour fermer
            if IsControlJustPressed(0, 38) and not Bennys.nuiOpen then
                Bennys.OpenMenu()
            elseif Bennys.nuiOpen and IsControlJustPressed(0, 200) then
                SendNUIMessage({ action = 'close' })
                Bennys.CloseMenu(false)
            end
            Wait(0)
        else
            if inZone then
                inZone = false
                if bennysUiId then pcall(function() exports.pop_v3dui:Remove(bennysUiId) end) end
                bennysUiId = nil
            end
            if Bennys.nuiOpen and IsControlJustPressed(0, 200) then
                SendNUIMessage({ action = 'close' })
                Bennys.CloseMenu(false)
            end
            Wait(500)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if bennysUiId then pcall(function() exports.pop_v3dui:Remove(bennysUiId) end) end
    if Bennys.nuiOpen then Bennys.CloseMenu(false) end
end)
