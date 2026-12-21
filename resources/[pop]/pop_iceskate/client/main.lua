-- pop_iceskate: client. Counters (rent / return with lacing animation) and the watcher that
-- turns the glide on inside the rink. The watcher only runs while the player has skates.
-- (Comptoirs et activation de la glisse sur la glace.)

local myState = ('player:%s'):format(GetPlayerServerId(PlayerId()))
local function dbg(msg, ...)
    if Config.Debug then print(('^5[pop_iceskate] ' .. msg .. '^7'):format(...)) end
end

local watching = false
-- Copie locale de l'état : dans un handler de state bag, LocalPlayer.state n'a pas encore
-- la nouvelle valeur. On garde donc celle reçue par le handler.
local myRink = LocalPlayer.state.pop_iceskate

local function rentedRink()
    return myRink
end

local function inZone(p, z)
    local dx, dy = p.x - z.center.x, p.y - z.center.y
    local h = math.rad(-(z.heading or 0.0))
    local lx = dx * math.cos(h) - dy * math.sin(h)
    local ly = dx * math.sin(h) + dy * math.cos(h)
    return math.abs(lx) <= z.length * 0.5 and math.abs(ly) <= z.width * 0.5
        and math.abs(p.z - z.center.z) <= (z.height or 6.0) * 0.5
end

local function canSkate(ped)
    return not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) and not Ice.IsCuffed()
        and not Ice.IsBusy()
end

-- Watcher: every 250 ms, glide on inside the rink, off outside. Stops with the skates.
local function watch()
    if watching then return end
    watching = true
    CreateThread(function()
        while rentedRink() do
            local rink = Config.Rinks[rentedRink()]
            local ped = PlayerPedId()
            local on = rink and canSkate(ped) and inZone(GetEntityCoords(ped), rink.zone)
            if on and not Skate.active then
                if Config.Debug then print('^5[pop_iceskate] on the ice: glide ON^7') end
                Skate.Start()
            elseif not on and Skate.active then
                if Config.Debug then print('^5[pop_iceskate] off the ice: glide OFF^7') end
                Skate.Stop()
            end
            Wait(250)
        end
        Skate.Stop()
        watching = false
    end)
end

AddStateBagChangeHandler('pop_iceskate', myState, function(_, _, value)
    dbg('state pop_iceskate = %s', tostring(value))
    myRink = value
    if value then
        watch()
    else
        Skate.Stop()
    end
end)

local function lacing(label)
    local a = Config.Anims.lacing
    return Ice.Progress(label, Config.LacingTime, a and { dict = a.dict, clip = a.clip, flag = a.flag or 1 } or nil)
end

local function rent(index, tier)
    dbg('rent clicked, rink %s, busy=%s, rented=%s', index, tostring(Ice.IsBusy()), tostring(rentedRink()))
    if Ice.IsBusy() then return end
    if rentedRink() then return Ice.Notify(L('already_rented'), 'error') end
    if Ice.IsCuffed() then return Ice.Notify(L('cuffed'), 'error') end
    CreateThread(function()
        -- The server checks money first, so nobody laces skates for nothing.
        local ok, reason, price, deposit, minutes = Callback.Await('pop_iceskate:canRent', index, tier)
        dbg('canRent -> ok=%s reason=%s price=%s deposit=%s', tostring(ok), tostring(reason), tostring(price), tostring(deposit))
        if not ok then return Ice.Notify(reason or L('error'), 'error') end
        if not Ice.Confirm(L('rent_title', minutes), L('rent_info', price, deposit), L('rent_button')) then return end
        local laced = lacing(L('lacing'))
        dbg('lacing done=%s', tostring(laced))
        if laced then
            TriggerServerEvent('pop_iceskate:server:rent', index, tier)
        end
    end)
end

local function giveBack(index)
    if Ice.IsBusy() then return end
    if rentedRink() ~= index then return Ice.Notify(L('no_skates'), 'error') end
    CreateThread(function()
        Skate.Stop()
        if lacing(L('unlacing')) then
            TriggerServerEvent('pop_iceskate:server:return', index)
        end
    end)
end

CreateThread(function()
    while not Bridge.IsLoaded() do Wait(500) end
    for index, rink in ipairs(Config.Rinks) do
        Ice.AddBlip(rink)
        Ice.AddCounter(index, rink, {
            rent = function(tier) rent(index, tier) end,
            giveBack = function() giveBack(index) end,
            hasSkates = function() return rentedRink() == index end,
        })
    end
    if rentedRink() then watch() end -- resource restarted while skating
end)

-- Ice without skates: walking is fine, running or sprinting makes you slip and fall.
-- Far from every rink the loop sleeps 2 s; near one it checks 5 times a second.
-- (Sur la glace sans patins : marcher = OK, courir = chute.)
CreateThread(function()
    local slip = Config.IceSlip
    if not slip or slip.enabled == false then return end
    local runSince, lastFall = nil, 0
    while true do
        local ped = PlayerPedId()
        local p = GetEntityCoords(ped)
        local near, onIce = false, false
        for _, rink in ipairs(Config.Rinks) do
            local z = rink.zone
            local reach = math.max(z.length, z.width) * 0.5 + 10.0
            if #(p.xy - z.center.xy) < reach then
                near = true
                if inZone(p, z) then onIce = true break end
            end
        end
        local now = GetGameTimer()
        if onIce and not Skate.active and not rentedRink() and not IsPedInAnyVehicle(ped, false)
            and not IsPedRagdoll(ped) and not IsEntityDead(ped)
            and (IsPedRunning(ped) or IsPedSprinting(ped)) then
            runSince = runSince or now
            if now - runSince >= slip.delay and now - lastFall >= slip.cooldown then
                lastFall, runSince = now, nil
                local f = GetEntityForwardVector(ped)
                SetPedToRagdollWithFall(ped, slip.ragdollTime, slip.ragdollTime, 1, f.x, f.y, f.z,
                    1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                Ice.Notify(L('slipped'), 'info')
            end
        else
            runSince = nil
        end
        Wait(near and 200 or 2000)
    end
end)

RegisterNetEvent('pop_iceskate:client:forceStop', function()
    Skate.Stop()
end)

-- Debug only: draws the rink zones (Config.Debug = true).
if Config.Debug then
    CreateThread(function()
        while true do
            local p = GetEntityCoords(PlayerPedId())
            local near = false
            for _, rink in ipairs(Config.Rinks) do
                local z = rink.zone
                if #(p - z.center) < 100.0 then
                    near = true
                    local h = math.rad(z.heading or 0.0)
                    local cx, cy, hl, hw = z.center.x, z.center.y, z.length * 0.5, z.width * 0.5
                    local pts = {}
                    for i, c in ipairs({ { hl, hw }, { -hl, hw }, { -hl, -hw }, { hl, -hw } }) do
                        pts[i] = vec3(cx + c[1] * math.cos(h) - c[2] * math.sin(h),
                            cy + c[1] * math.sin(h) + c[2] * math.cos(h), z.center.z)
                    end
                    for i = 1, 4 do
                        local a, b = pts[i], pts[i % 4 + 1]
                        DrawLine(a.x, a.y, a.z, b.x, b.y, b.z, 93, 144, 236, 255)
                    end
                end
            end
            Wait(near and 0 or 1000)
        end
    end)
end
