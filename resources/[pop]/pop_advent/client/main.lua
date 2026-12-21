-- pop_advent: client. The calendar clerk (Unbbound interaction point, or our own AllSide-style
-- prompt), the "CALENDRIER DE NOËL" sign, and the calendar window. Nothing runs far away.
-- (Loueur du calendrier, panneau et fenêtre du calendrier.)

local cfg = Config.Clerk
local ped, pointId, uiOpen = nil, nil, false

local function useUnbbound()
    return Config.Unbbound ~= false and GetResourceState('unbbound') == 'started'
end

local function unb(fn, ...)
    local args = table.pack(...)
    return pcall(function() return exports.unbbound[fn](exports.unbbound, table.unpack(args, 1, args.n)) end)
end

local function notify(msg, kind)
    if useUnbbound() and unb('Notify', msg, kind or 'info', Config.NotifyDuration) then return end
    SendNUIMessage({ action = 'adv:notify', message = msg, type = kind or 'info', duration = Config.NotifyDuration })
end

RegisterNetEvent('pop_advent:client:notify', notify)

------------------------------------------------------------------------
-- Calendar window
------------------------------------------------------------------------
local function openCalendar()
    if uiOpen then return end
    CreateThread(function()
        local days = Callback.Await('pop_advent:state')
        if not days then return end
        uiOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'adv:open', days = days })
    end)
end

local function closeCalendar()
    uiOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'adv:close' })
end

RegisterNUICallback('adv:openBox', function(_, cb)
    TriggerServerEvent('pop_advent:server:open')
    cb('ok')
end)

RegisterNUICallback('adv:close', function(_, cb)
    closeCalendar()
    cb('ok')
end)

RegisterNetEvent('pop_advent:client:opened', function(day, reward)
    SendNUIMessage({ action = 'adv:opened', day = day, reward = reward })
    PlaySoundFrontend(-1, 'CHECKPOINT_PERFECT', 'HUD_MINI_GAME_SOUNDSET', true)
    notify(L('opened', day, reward), 'success')
end)

------------------------------------------------------------------------
-- Clerk, prompt and sign
------------------------------------------------------------------------
local function front()
    local c = cfg.coords
    local h = math.rad(c.w)
    return vector3(c.x - math.sin(h) * cfg.reach, c.y + math.cos(h) * cfg.reach, c.z)
end

local function spawnPed()
    local hash = joaat(cfg.pedModel)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(10) end
    local c = cfg.coords
    local p = CreatePed(4, hash, c.x, c.y, c.z - 1.0, c.w, false, false)
    SetModelAsNoLongerNeeded(hash)
    if p == 0 then return nil end
    SetEntityInvincible(p, true)
    FreezeEntityPosition(p, true)
    SetBlockingOfNonTemporaryEvents(p, true)
    if cfg.scenario then TaskStartScenarioInPlace(p, cfg.scenario, 0, true) end
    return p
end

-- AllSide-look sign: grey spaced over-title, bold white title, short pink bar.
local FONT, OVER, TITLE = 0, 0.26, 0.42
local sign

local function textWidth(text, scale)
    SetTextFont(FONT)
    SetTextScale(0.0, scale)
    BeginTextCommandGetWidth('STRING')
    AddTextComponentSubstringPlayerName(text)
    return EndTextCommandGetWidth(true)
end

local function drawText(text, scale, y, r, g, b, a)
    SetTextFont(FONT)
    SetTextScale(0.0, scale)
    SetTextColour(r, g, b, a)
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.0, y)
end

local function spaced(text)
    if Locales[Config.Locale] and Locales[Config.Locale]._rtl then return text end
    local out = {}
    for _, c in utf8.codes(text) do out[#out + 1] = utf8.char(c) end
    return table.concat(out, ' ')
end

local function drawSign(pos, alpha)
    if not sign then
        local over, title = spaced(L('sign_over')), L('sign_title')
        local w = math.max(textWidth(over, OVER), textWidth(title, TITLE))
        local h1, h2 = GetRenderedCharacterHeight(OVER, FONT), GetRenderedCharacterHeight(TITLE, FONT)
        sign = { over = over, title = title, w = w + 0.022, h1 = h1, h = h1 + h2 + 0.022 }
    end
    local top = -sign.h / 2
    SetDrawOrigin(pos.x, pos.y, pos.z, 0)
    DrawRect(0.0, 0.0, sign.w, sign.h, 24, 25, 22, math.floor(175 * alpha))
    drawText(sign.over, OVER, top + 0.006, 186, 186, 187, math.floor(255 * alpha))
    drawText(sign.title, TITLE, top + 0.006 + sign.h1 + 0.002, 255, 255, 255, math.floor(255 * alpha))
    DrawRect(0.0, top + sign.h - 0.0035, math.min(sign.w * 0.3, 0.03), 0.003, 245, 120, 147, math.floor(255 * alpha))
    ClearDrawOrigin()
end

CreateThread(function()
    while not Bridge.IsLoaded() do Wait(500) end
    local c = cfg.coords
    local signPos = vector3(c.x, c.y, c.z + (Config.SignHeight or 3.7))
    local point = front()

    if useUnbbound() then
        local ok, id = unb('addInteractionPoint', {
            coords = c.xyz, message = L('clerk'), icon = 'gift', dist = cfg.distance + cfg.reach,
            heading = c.w, ped = cfg.pedModel, scenario = cfg.scenario, onPress = openCalendar,
        })
        if ok then pointId = id end
    end
    if not pointId then ped = spawnPed() end

    if Config.Blip then
        local b = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(b, Config.Blip.sprite or 266)
        SetBlipColour(b, Config.Blip.color or 1)
        SetBlipScale(b, Config.Blip.scale or 0.8)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(L('blip'))
        EndTextCommandSetBlipName(b)
    end

    local shown = false
    while true do
        local me = PlayerPedId()
        local p = GetEntityCoords(me)
        local d = #(p - signPos)
        if d < 25.0 then
            drawSign(signPos, d < 20.0 and 1.0 or (25.0 - d) / 5.0)
            if not pointId then
                local near = #(p - point) < cfg.distance and not uiOpen and not IsPedInAnyVehicle(me, false)
                if near ~= shown then
                    shown = near
                    SendNUIMessage({ action = 'adv:prompt', show = near, key = Config.Keys.Interact.label, label = L('prompt') })
                end
                if near and IsControlJustPressed(0, Config.Keys.Interact.control) then
                    shown = false
                    SendNUIMessage({ action = 'adv:prompt', show = false })
                    openCalendar()
                end
            end
            Wait(0)
        else
            if shown then
                shown = false
                SendNUIMessage({ action = 'adv:prompt', show = false })
            end
            Wait(1000)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if uiOpen then SetNuiFocus(false, false) end
    if pointId then unb('removeInteractionPoint', pointId) end
    if ped and DoesEntityExist(ped) then DeleteEntity(ped) end
end)
