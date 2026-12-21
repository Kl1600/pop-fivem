-- pop_iceskate: client display layer. Unbbound (AllSide) when its resource runs, otherwise the
-- POP bridge. Every Unbbound call is protected: a missing export never breaks the script.
-- (Couche d'affichage : Unbbound si présent, sinon le bridge POP.)

Ice = {}

local HINTS_ID = 'pop_iceskate:skate'
local counters = {}   -- { kind = 'unbbound' | 'bridge', id, ped }
local blips = {}

function Ice.UseUnbbound()
    return Config.Unbbound ~= false and GetResourceState('unbbound') == 'started'
end

local function unb(fn, ...)
    local args = table.pack(...)
    local ok, res = pcall(function() return exports.unbbound[fn](exports.unbbound, table.unpack(args, 1, args.n)) end)
    if not ok and Config.Debug then print(('^3[pop_iceskate] unbbound:%s failed: %s^7'):format(fn, tostring(res))) end
    return ok, res
end

--- Notification: Unbbound Notify, else the script's own NUI in the AllSide look.
function Ice.Notify(msg, notifyType)
    notifyType = notifyType or 'info'
    if Ice.UseUnbbound() and unb('Notify', msg, notifyType, Config.NotifyDuration) then return end
    SendNUIMessage({ action = 'ice:notify', message = msg, type = notifyType, duration = Config.NotifyDuration })
end

RegisterNetEvent('pop_iceskate:client:notify', function(msg, notifyType)
    Ice.Notify(msg, notifyType)
end)

--- Progress bar: Unbbound StartProgress (visual only, so the wait, the animation and the
--- cancel key are handled here), else the POP bridge. Returns true when finished.
local progressBusy = false

function Ice.IsBusy()
    return progressBusy or Bridge.IsBusy()
end

function Ice.Progress(label, duration, anim)
    if not Ice.UseUnbbound() or not unb('StartProgress', { label = label, duration = duration }) then
        return Bridge.Progress(label, duration, { canCancel = true, anim = anim })
    end
    progressBusy = true
    local ped = PlayerPedId()
    if anim and anim.dict then
        RequestAnimDict(anim.dict)
        local timeout = GetGameTimer() + 2000
        while not HasAnimDictLoaded(anim.dict) and GetGameTimer() < timeout do Wait(0) end
        if HasAnimDictLoaded(anim.dict) then
            TaskPlayAnim(ped, anim.dict, anim.clip, 3.0, 3.0, -1, anim.flag or 1, 0.0, false, false, false)
        end
    end
    local finish, cancelled = GetGameTimer() + duration, false
    while GetGameTimer() < finish do
        DisableControlAction(0, 30, true) -- move left / right
        DisableControlAction(0, 31, true) -- move forward / back
        DisableControlAction(0, 21, true) -- sprint
        DisableControlAction(0, 22, true) -- jump
        DisableControlAction(0, 24, true) -- attack
        DisableControlAction(0, 25, true) -- aim
        if IsEntityDead(ped) or IsPedRagdoll(ped) or IsControlJustPressed(0, Config.Keys.Cancel.control) then
            cancelled = true
            break
        end
        Wait(0)
    end
    if cancelled then unb('CancelProgress') end
    if anim and anim.dict then
        StopAnimTask(ped, anim.dict, anim.clip, 1.0)
        RemoveAnimDict(anim.dict)
    end
    progressBusy = false
    if cancelled then Ice.Notify(L('progress_cancelled'), 'error') end
    return not cancelled
end

--- Confirmation before paying: Unbbound createPrompt (in a thread). Without Unbbound, no
--- window: the price is shown in a notification and the rental goes on.
--- Returns true (confirmed), false (refused / closed).
local confirmPending = nil

RegisterNUICallback('ice:confirm', function(data, cb)
    SetNuiFocus(false, false)
    if confirmPending then
        local p = confirmPending
        confirmPending = nil
        p:resolve(data and data.accepted == true)
    end
    cb('ok')
end)

local function nuiConfirm(title, description, confirmLabel)
    if confirmPending then return false end
    confirmPending = promise.new()
    local p = confirmPending
    SendNUIMessage({
        action = 'ice:confirm', overtitle = L('blip_name'), title = title, description = description,
        confirm = confirmLabel, cancel = L('cancel'),
    })
    SetNuiFocus(true, true)
    return Citizen.Await(p)
end

function Ice.Confirm(title, description, confirmLabel)
    if not Ice.UseUnbbound() then return nuiConfirm(title, description, confirmLabel) end
    local okOpen, open = unb('isPromptOpen')
    if okOpen and open then return false end
    local p = promise.new()
    local ok = unb('createPrompt', title, description, confirmLabel, function(accepted)
        p:resolve(accepted == true)
    end)
    if not ok then return nuiConfirm(title, description, confirmLabel) end
    return Citizen.Await(p)
end

--- Key hints while skating. Unbbound: hint bar with the player's real keys.
--- Fallback: the script's own NUI pills (bottom right), with the player's real keys too.
local KEY_FALLBACK = { [32] = 'W', [33] = 'S', [34] = 'A', [35] = 'D', [22] = 'SPACE' }

local function keyName(control)
    local btn = GetControlInstructionalButton(0, control, true) or ''
    local name = btn:match('^t_(.+)$')
    if name and name ~= '' then return name:upper() end
    return KEY_FALLBACK[control] or '?'
end

local hintsShown = false

function Ice.ShowHints()
    if Ice.UseUnbbound() then
        local ok = unb('showKeyHints', HINTS_ID, {
            { key = 32, label = L('hint_push') },
            { key = 33, label = L('hint_brake') },
            { key = { 34, 35 }, label = L('hint_turn') },
            { key = 22, label = L('hint_jump') },
        }, { anchor = 'bottom-right', direction = 'row' })
        if ok then return end
    end
    hintsShown = true
    SendNUIMessage({ action = 'ice:hints', show = true, items = {
        { keys = { keyName(32) }, label = L('hint_push') },
        { keys = { keyName(33) }, label = L('hint_brake') },
        { keys = { keyName(34), keyName(35) }, label = L('hint_turn') },
        { keys = { keyName(22) }, label = L('hint_jump') },
    } })
end

function Ice.HideHints()
    if Ice.UseUnbbound() then unb('hideKeyHints', HINTS_ID) end
    if hintsShown then
        hintsShown = false
        SendNUIMessage({ action = 'ice:hints', show = false })
    end
end

local function loadModel(model)
    local hash = type(model) == 'string' and joaat(model) or model
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > timeout then return nil end
        Wait(10)
    end
    return hash
end

-- Counter ped for the bridge mode (Unbbound spawns its own).
local function spawnCounterPed(c)
    local hash = c.pedModel and loadModel(c.pedModel)
    if not hash then return nil end
    local ped = CreatePed(4, hash, c.coords.x, c.coords.y, c.coords.z - 1.0, c.coords.w, false, false)
    SetModelAsNoLongerNeeded(hash)
    if ped == 0 then return nil end
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    if c.scenario then TaskStartScenarioInPlace(ped, c.scenario, 0, true) end
    return ped
end

-- Sign above the counter clerk's head ("LOCATION PATINS"). Drawn only within 20 m;
-- far away the loop sleeps 1 s. (Texte au-dessus du loueur.)
local signs = {}

-- AllSide look: black translucent block, small spaced grey over-title ("PATINOIRE"),
-- bold white title, short pink segment under it (like the active tab of the base menus).
local SIGN_FONT = 0
local OVER_SCALE, TITLE_SCALE = 0.26, 0.42

local function spaced(text)
    if Locales[Config.Locale] and Locales[Config.Locale]._rtl then return text end
    local out = {}
    for _, c in utf8.codes(text) do out[#out + 1] = utf8.char(c) end
    return table.concat(out, ' ')
end

local function textWidth(text, scale)
    SetTextFont(SIGN_FONT)
    SetTextScale(0.0, scale)
    BeginTextCommandGetWidth('STRING')
    AddTextComponentSubstringPlayerName(text)
    return EndTextCommandGetWidth(true)
end

local function drawText(text, scale, y, r, g, b, a)
    SetTextFont(SIGN_FONT)
    SetTextScale(0.0, scale)
    SetTextColour(r, g, b, a)
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.0, y)
end

local sign = nil -- cached sizes (computed once, same text for every counter)

local function drawSign(pos, alpha)
    if not sign then
        local over, title = spaced(L('blip_name'):upper()), L('counter_sign')
        local w = math.max(textWidth(over, OVER_SCALE), textWidth(title, TITLE_SCALE))
        local h1 = GetRenderedCharacterHeight(OVER_SCALE, SIGN_FONT)
        local h2 = GetRenderedCharacterHeight(TITLE_SCALE, SIGN_FONT)
        sign = { over = over, title = title, w = w + 0.022, h1 = h1, h2 = h2, h = h1 + h2 + 0.022 }
    end
    local top = -sign.h / 2
    SetDrawOrigin(pos.x, pos.y, pos.z, 0)
    DrawRect(0.0, 0.0, sign.w, sign.h, 24, 25, 22, math.floor(175 * alpha))
    drawText(sign.over, OVER_SCALE, top + 0.006, 186, 186, 187, math.floor(255 * alpha))
    drawText(sign.title, TITLE_SCALE, top + 0.006 + sign.h1 + 0.002, 255, 255, 255, math.floor(255 * alpha))
    local barW = math.min(sign.w * 0.3, 0.03)
    DrawRect(0.0, top + sign.h - 0.0035, barW, 0.003, 245, 120, 147, math.floor(255 * alpha))
    ClearDrawOrigin()
end

local function addSign(coords)
    signs[#signs + 1] = vector3(coords.x, coords.y, coords.z + (Config.SignHeight or 1.15))
    local index = #signs
    if index > 1 then return index end
    CreateThread(function()
        while #signs > 0 do
            local p = GetEntityCoords(PlayerPedId())
            local near = false
            for _, pos in ipairs(signs) do
                local d = #(p - pos)
                if d < 20.0 then
                    near = true
                    drawSign(pos, d < 15.0 and 1.0 or (20.0 - d) / 5.0)
                end
            end
            Wait(near and 0 or 1000)
        end
    end)
    return index
end

--- Counter of a rink: "Rent" and "Return" choices.
--- handlers = { rent = fn(), giveBack = fn(), hasSkates = fn() -> bool }
function Ice.AddCounter(index, rink, handlers)
    local c = rink.counter
    local signIndex = addSign(c.coords)
    -- One "Rent N min" choice per duration, then "Return".
    local unbOptions, targetOptions = {}, {}
    for tier, d in ipairs(Config.Durations) do
        local label = L('rent_option', d.minutes)
        local function onRent() handlers.rent(tier) end
        unbOptions[#unbOptions + 1] = { message = label, icon = 'person-skating', onPress = onRent }
        targetOptions[#targetOptions + 1] = {
            label = label, icon = 'fas fa-person-skating', distance = 2.5,
            canInteract = function() return not handlers.hasSkates() end,
            onSelect = onRent,
        }
    end
    unbOptions[#unbOptions + 1] = { message = L('give_back'), icon = 'rotate-left', onPress = handlers.giveBack }
    targetOptions[#targetOptions + 1] = {
        label = L('give_back'), icon = 'fas fa-rotate-left', distance = 2.5,
        canInteract = function() return handlers.hasSkates() end,
        onSelect = handlers.giveBack,
    }
    if Ice.UseUnbbound() then
        local ok, id = unb('addInteractionPoint', {
            coords = c.coords.xyz,
            message = L('counter'),
            icon = 'person-skating',
            dist = (Config.InteractDistance or 3.0) + (Config.CounterReach or 1.6),
            heading = c.coords.w,
            ped = c.pedModel,
            scenario = c.scenario,
            options = unbOptions,
        })
        if ok and id then
            counters[#counters + 1] = { kind = 'unbbound', id = id }
            return
        end
    end

    -- Without Unbbound: our own interaction point in the AllSide look (key + choices with the
    -- mouse wheel), no third-eye / alt-click.
    local ped = spawnCounterPed(c)
    -- The prompt point is in front of the counter (the clerk stands behind it).
    local h = math.rad(c.coords.w)
    local reach = Config.CounterReach or 1.6
    local front = c.coords.xyz + vector3(-math.sin(h) * reach, math.cos(h) * reach, 0.0)
    counters[#counters + 1] = { kind = 'own', rink = index, coords = front, ped = ped, options = targetOptions,
        sign = signIndex }
    Ice.StartInteractions()
end

local interacting = false

--- Moves the clerk of a rink (tuning command). Only the counters drawn by this script
--- (without Unbbound) move live; the values are printed to be copied into config.lua.
function Ice.PlaceClerk(index, pos, heading)
    local rink = Config.Rinks[index]
    if not rink then return false end
    rink.counter.coords = vector4(pos.x, pos.y, pos.z, heading)
    local moved = false
    for _, c in ipairs(counters) do
        if c.kind == 'own' and c.rink == index then
            if c.ped and DoesEntityExist(c.ped) then
                FreezeEntityPosition(c.ped, false)
                SetEntityCoordsNoOffset(c.ped, pos.x, pos.y, pos.z - 1.0, false, false, false)
                SetEntityHeading(c.ped, heading)
                FreezeEntityPosition(c.ped, true)
            end
            local h = math.rad(heading)
            local reach = Config.CounterReach or 1.6
            c.coords = pos + vector3(-math.sin(h) * reach, math.cos(h) * reach, 0.0)
            if c.sign and signs[c.sign] then
                signs[c.sign] = vector3(pos.x, pos.y, pos.z + (Config.SignHeight or 1.15))
            end
            moved = true
        end
    end
    return moved
end

local function visibleOptions(c)
    local out = {}
    for _, o in ipairs(c.options) do
        if not o.canInteract or o.canInteract() then out[#out + 1] = o end
    end
    return out
end

-- Near a counter: show the choices, mouse wheel to pick, E to confirm. Far from every counter: the loop sleeps 1 s.
function Ice.StartInteractions()
    if interacting then return end
    interacting = true
    CreateThread(function()
        local selected, shownKey = 1, nil
        local interactKey = Config.Keys.Interact.control
        while interacting do
            local me = PlayerPedId()
            local p = GetEntityCoords(me)
            local near, nearDist = nil, Config.InteractDistance or 3.0
            for _, c in ipairs(counters) do
                if c.kind == 'own' then
                    local d = #(p - c.coords)
                    if d < nearDist then near, nearDist = c, d end
                end
            end
            local opts = near and not Ice.IsBusy() and not IsPedInAnyVehicle(me, false) and visibleOptions(near) or {}
            if #opts > 0 then
                if selected > #opts then selected = 1 end
                DisableControlAction(0, 14, true) -- wheel down (weapon next)
                DisableControlAction(0, 15, true) -- wheel up (weapon prev)
                DisableControlAction(0, 37, true) -- weapon wheel
                if IsDisabledControlJustPressed(0, 14) then selected = selected % #opts + 1 end
                if IsDisabledControlJustPressed(0, 15) then selected = (selected - 2) % #opts + 1 end
                local labels = {}
                for i, o in ipairs(opts) do labels[i] = o.label end
                local key = table.concat(labels, '|') .. '#' .. selected
                if key ~= shownKey then
                    shownKey = key
                    SendNUIMessage({ action = 'ice:interact', show = true, title = L('counter'),
                        key = Config.Keys.Interact.label, options = labels, selected = selected,
                        wheel = #opts > 1 })
                end
                if IsControlJustPressed(0, interactKey) then
                    local o = opts[selected]
                    shownKey = nil
                    SendNUIMessage({ action = 'ice:interact', show = false })
                    o.onSelect()
                    Wait(500)
                end
                Wait(0)
            else
                if shownKey then
                    shownKey = nil
                    SendNUIMessage({ action = 'ice:interact', show = false })
                end
                Wait(near and 250 or 1000)
            end
        end
        SendNUIMessage({ action = 'ice:interact', show = false })
    end)
end

function Ice.AddBlip(rink)
    if not rink.blip then return end
    local z = rink.blip.coords or rink.zone.center
    local blip = AddBlipForCoord(z.x, z.y, z.z)
    SetBlipSprite(blip, rink.blip.sprite or 197)
    SetBlipColour(blip, rink.blip.color or 3)
    SetBlipScale(blip, rink.blip.scale or 0.7)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(L('blip_name'))
    EndTextCommandSetBlipName(blip)
    blips[#blips + 1] = blip
end

--- Unbbound cuffed state (read-only state bag), also read on other frameworks if set.
function Ice.IsCuffed()
    return LocalPlayer.state.cuffed and true or false
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    Ice.HideHints()
    for _, c in ipairs(counters) do
        if c.kind == 'unbbound' then
            unb('removeInteractionPoint', c.id)
        elseif c.ped and DoesEntityExist(c.ped) then
            DeleteEntity(c.ped)
        end
    end
    for _, b in ipairs(blips) do RemoveBlip(b) end
    signs = {}
    interacting = false
end)
