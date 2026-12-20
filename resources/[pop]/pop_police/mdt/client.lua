-- POP Police : MDT v2, côté client (/911, rue d'un appel, GPS, vue caméra).
-- Aucune boucle au repos : le seul thread Wait(0) tourne pendant une vue caméra et s'arrête à la sortie.

local MDT = Config.Mdt or {}
local EMERGENCY = MDT.Emergency or {}
local COMMAND = EMERGENCY.command or '911'
local MAX_TURN = tonumber(MDT.CameraMaxTurn) or 45.0
local MAX_PITCH = 20.0
local MIN_FOV = 20.0
local FAR_DISTANCE = 400.0
local SWITCH_DELAY = 500
local LOST_DELAY = 2000

local function started(name)
    return GetResourceState(name) == 'started'
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

------------------------------------------------------------------------
-- Rue : « rue 1 », ou « rue 1 / rue 2 » à un croisement (80 car. max)
------------------------------------------------------------------------

local function streetAt(x, y, z)
    local h1, h2 = GetStreetNameAtCoord(x + 0.0, y + 0.0, z + 0.0)
    local s1 = (h1 and h1 ~= 0) and GetStreetNameFromHashKey(h1) or ''
    local s2 = (h2 and h2 ~= 0) and GetStreetNameFromHashKey(h2) or ''
    local street = s1
    if s1 ~= '' and s2 ~= '' and s2 ~= s1 then
        street = s1 .. ' / ' .. s2
    elseif s1 == '' then
        street = s2
    end
    return street:sub(1, 80)
end

------------------------------------------------------------------------
-- /911 <message>
------------------------------------------------------------------------

RegisterCommand(COMMAND, function(_, args)
    local msg = table.concat(args or {}, ' '):match('^%s*(.-)%s*$') or ''
    if msg == '' then
        Bridge.Notify(L('mdt_911_usage'), 'error')
        return
    end
    local c = GetEntityCoords(PlayerPedId())
    -- La position est relue par le serveur sur le ped : seule la rue part d'ici.
    TriggerServerEvent('pop_police:server:call911', msg, streetAt(c.x, c.y, c.z))
end, false)

CreateThread(function()
    if started('chat') then
        TriggerEvent('chat:addSuggestion', '/' .. COMMAND, L('mdt_911_help'))
    end
end)

------------------------------------------------------------------------
-- GPS et rue demandés par le serveur
------------------------------------------------------------------------

RegisterNetEvent('pop_police:client:waypoint', function(d)
    if type(d) ~= 'table' then return end
    local x, y = tonumber(d.x), tonumber(d.y)
    if not x or not y then return end
    SetNewWaypoint(x + 0.0, y + 0.0)
    Bridge.Notify(L('mdt_gps_set'), 'success')
end)

RegisterNetEvent('pop_police:client:streetFor', function(callId, c)
    callId = tonumber(callId)
    if not callId or type(c) ~= 'table' then return end
    local x, y, z = tonumber(c.x), tonumber(c.y), tonumber(c.z) or 0.0
    if not x or not y then return end
    TriggerServerEvent('pop_police:server:callStreet', callId, streetAt(x, y, z))
end)

------------------------------------------------------------------------
-- Vue caméra
------------------------------------------------------------------------

local view = nil -- { ped, frozen, health, cam, data, baseX, baseZ, rotX, rotZ, fov, maxFov, far, lastSwitch, lostUntil }
local seq = 0    -- la dernière vue demandée gagne (changement rapide de caméra)

local EXIT_KEYS = { 200, 202, 177 } -- Échap, Retour, Retour arrière

local function parseView(d)
    if type(d) ~= 'table' or type(d.coords) ~= 'table' and type(d.coords) ~= 'vector3' then return nil end
    local c, r = d.coords, d.rot or {}
    local x, y, z = tonumber(c.x), tonumber(c.y), tonumber(c.z)
    if not x or not y or not z then return nil end
    local fov = clamp(tonumber(d.fov) or 60.0, MIN_FOV, 100.0)
    return {
        label = tostring(d.label or ''),
        group = tostring(d.group or ''),
        coords = vec3(x, y, z),
        rotX = tonumber(r.x) or 0.0,
        rotZ = tonumber(r.z) or 0.0,
        fov = fov,
    }
end

local function waitFade(out)
    local limit = GetGameTimer() + 600
    while GetGameTimer() < limit do
        if out and IsScreenFadedOut() then return end
        if not out and IsScreenFadedIn() then return end
        Wait(0)
    end
end

--- reopen : rouvre la tablette sur l'onglet Caméras. notify : prévient le serveur.
local function exitView(reopen, notify)
    local v = view
    if not v then return end
    view = nil
    seq = seq + 1
    RenderScriptCams(false, false, 0, true, true)
    if v.cam and DoesCamExist(v.cam) then DestroyCam(v.cam, false) end
    ClearFocus()
    ClearTimecycleModifier()
    if not v.frozen and DoesEntityExist(v.ped) then FreezeEntityPosition(v.ped, false) end
    if IsScreenFadedOut() or IsScreenFadingOut() then DoScreenFadeIn(200) end
    if notify ~= false then TriggerServerEvent('pop_police:server:cameraClosed') end
    if reopen and started('pop_tablet') then
        pcall(function() exports.pop_tablet:OpenApp('pop_police_mdt', { open = 'cameras' }) end)
    end
end

local function drawText(x, y, text, scale, r, g, b, center)
    SetTextFont(4)
    SetTextScale(0.0, scale)
    SetTextColour(r or 255, g or 255, b or 255, 220)
    SetTextDropShadow()
    SetTextOutline()
    if center then SetTextCentre(true) end
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x, y)
end

local function drawOverlay(v, now)
    local d = v.data
    local y = 0.80
    if v.far then
        drawText(0.015, y - 0.03, L('mdt_cam_range'), 0.32, 255, 200, 80)
    end
    drawText(0.015, y, d.label, 0.48)
    drawText(0.015, y + 0.035, d.group, 0.36, 200, 200, 200)
    local clock = ('%02d:%02d'):format(GetClockHours(), GetClockMinutes())
    drawText(0.015, y + 0.065, clock, 0.36)
    if (now // 600) % 2 == 0 then
        drawText(0.06, y + 0.065, L('mdt_cam_rec'), 0.36, 255, 60, 60)
    end
    drawText(0.015, y + 0.11, L('mdt_cam_help'), 0.30, 220, 220, 220)
end

local function viewLoop()
    CreateThread(function()
        while view do
            local v = view
            local now = GetGameTimer()
            DisableAllControlActions(0)
            HideHudAndRadarThisFrame()

            if v.lostUntil then
                -- Signal perdu : écran noir 2 s puis sortie.
                DrawRect(0.5, 0.5, 1.0, 1.0, 0, 0, 0, 255)
                drawText(0.5, 0.47, L('mdt_cam_lost'), 0.6, 255, 255, 255, true)
                if now >= v.lostUntil then exitView(true, true) end
            else
                local ped = v.ped
                local health = GetEntityHealth(ped)
                if IsEntityDead(ped) or health < v.health then
                    -- Mort ou dégâts : sortie immédiate, sans rouvrir la tablette.
                    exitView(false, true)
                else
                    if health > v.health then v.health = health end

                    if v.cam then
                        local speed = 6.0 * (v.fov / v.maxFov)
                        local mx = GetDisabledControlNormal(0, 1)
                        local my = GetDisabledControlNormal(0, 2)
                        if mx ~= 0.0 or my ~= 0.0 then
                            v.rotZ = clamp(v.rotZ - mx * speed, v.baseZ - MAX_TURN, v.baseZ + MAX_TURN)
                            v.rotX = clamp(v.rotX - my * speed, v.baseX - MAX_PITCH, v.baseX + MAX_PITCH)
                            SetCamRot(v.cam, v.rotX, 0.0, v.rotZ, 2)
                        end

                        local zoomIn = IsDisabledControlJustPressed(0, 241) or IsDisabledControlJustPressed(0, 15)
                        local zoomOut = IsDisabledControlJustPressed(0, 242) or IsDisabledControlJustPressed(0, 14)
                        if zoomIn or zoomOut then
                            v.fov = clamp(v.fov + (zoomIn and -4.0 or 4.0), MIN_FOV, v.maxFov)
                            SetCamFov(v.cam, v.fov)
                        end

                        if now - v.lastSwitch >= SWITCH_DELAY then
                            local dir = IsDisabledControlJustPressed(0, 175) and 1
                                or IsDisabledControlJustPressed(0, 174) and -1 or nil
                            if dir then
                                v.lastSwitch = now
                                TriggerServerEvent('pop_police:server:cameraSwitch', dir)
                            end
                        end

                        drawOverlay(v, now)
                    end

                    for i = 1, #EXIT_KEYS do
                        -- Au relâchement : la touche ne rouvre pas le menu pause après la sortie.
                        if IsDisabledControlJustReleased(0, EXIT_KEYS[i]) then
                            exitView(true, true)
                            break
                        end
                    end
                end
            end
            Wait(0)
        end
    end)
end

RegisterNetEvent('pop_police:client:cameraView', function(d)
    local c = parseView(d)
    if not c then return end
    seq = seq + 1
    local my = seq

    if not view then
        local ped = PlayerPedId()
        if IsEntityDead(ped) then
            TriggerServerEvent('pop_police:server:cameraClosed')
            return
        end
        if started('pop_tablet') then pcall(function() exports.pop_tablet:Close() end) end
        view = {
            ped = ped,
            frozen = IsEntityPositionFrozen(ped),
            health = GetEntityHealth(ped),
            lastSwitch = 0,
        }
        FreezeEntityPosition(ped, true)
        viewLoop()
    end

    -- Fondu aussi au changement de caméra : masque le chargement de la nouvelle zone.
    DoScreenFadeOut(200)
    waitFade(true)
    if my ~= seq or not view then return end

    local v = view
    local x, y, z = c.coords.x, c.coords.y, c.coords.z
    SetFocusPosAndVel(x, y, z, 0.0, 0.0, 0.0)
    local cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', x, y, z, c.rotX, 0.0, c.rotZ, c.fov, false, 2)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)
    if v.cam and DoesCamExist(v.cam) then DestroyCam(v.cam, false) end

    v.cam, v.data = cam, c
    v.baseX, v.baseZ, v.rotX, v.rotZ = c.rotX, c.rotZ, c.rotX, c.rotZ
    v.fov, v.maxFov = c.fov, c.fov
    v.lostUntil = nil
    v.far = #(GetEntityCoords(v.ped) - c.coords) > FAR_DISTANCE

    SetTimecycleModifier('CAMERA_secuirity')
    SetTimecycleModifierStrength(0.6)

    Wait(150)
    if my == seq and view then DoScreenFadeIn(200) end
end)

RegisterNetEvent('pop_police:client:cameraLost', function()
    local v = view
    if not v or v.lostUntil then return end
    if IsScreenFadedOut() or IsScreenFadingOut() then DoScreenFadeIn(200) end
    v.lostUntil = GetGameTimer() + LOST_DELAY
end)

------------------------------------------------------------------------
-- Aide au réglage des caméras (Config.Debug seulement)
------------------------------------------------------------------------

if Config.Debug then
    RegisterCommand('mdtcam', function()
        local c = GetFinalRenderedCamCoord()
        local r = GetFinalRenderedCamRot(2)
        local fov = GetFinalRenderedCamFov()
        print(("{ id = '', group = '', label = '', coords = vec3(%.1f, %.1f, %.1f), rot = vec3(%.1f, 0.0, %.1f), fov = %.1f },")
            :format(c.x, c.y, c.z, r.x, r.z, fov))
    end, false)
end

------------------------------------------------------------------------
-- Nettoyage
------------------------------------------------------------------------

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    exitView(false, false)
    if started('chat') then TriggerEvent('chat:removeSuggestion', '/' .. COMMAND) end
end)
