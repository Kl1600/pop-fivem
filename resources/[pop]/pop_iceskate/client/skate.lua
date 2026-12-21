-- pop_iceskate: glide physics. Runs every frame ONLY while the player skates (like driving);
-- nothing runs at rest. The ped keeps a pose animation locked in place, and its velocity
-- is set by our own momentum model: strides, low friction, carving, braking, jump, falls.
-- (Physique de glisse : tourne seulement pendant que le joueur patine.)

Skate = { active = false, worn = false }

local cfg = Config.Skate
local sqrt, rad, sin, cos, min, max = math.sqrt, math.rad, math.sin, math.cos, math.min, math.max

local vx, vy, heading = 0.0, 0.0, 0.0
local lastPush, lastJump, lastSetSpeed, slowFrames = 0, 0, 0.0, 0
local jumpUntil = 0 -- scripted hop: the game's fall state never takes over (no stumble)
local leftFoot, sway = true, 0.0 -- next stride foot, sideways push of the current stride
local animState, animDict, animClip = nil, nil, nil
local loadedDicts = {}

local function loadDict(dict)
    if loadedDicts[dict] then return true end
    if not DoesAnimDictExist(dict) then
        if Config.Debug then print(('^3[pop_iceskate] anim dict not found: %s^7'):format(dict)) end
        return false
    end
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > timeout then return false end
        Wait(0)
    end
    loadedDicts[dict] = true
    return true
end

local function stopAnim(ped)
    if animDict then StopAnimTask(ped, animDict, animClip, 2.0) end
    animState, animDict, animClip = nil, nil, nil
end

local function playAnim(ped, state)
    if animState == state then return end
    local a = Config.Anims[state]
    if not a then stopAnim(ped) return end
    animState = state
    if not loadDict(a.dict) then return end
    if animDict == a.dict and animClip == a.clip and IsEntityPlayingAnim(ped, a.dict, a.clip, 3) then return end
    -- flag 1 = loop; lockX / lockY = true: the animation never moves the ped by itself.
    TaskPlayAnim(ped, a.dict, a.clip, 4.0, 4.0, -1, 1, 0.0, true, true, false)
    animDict, animClip = a.dict, a.clip
end

-- One stride: left / right foot in turn (move_ballistic wstop_l_0 / wstop_r_0), played once.
-- A faster blend when starting from slow, like the original skates script.
local function playStride(ped, slow)
    local a = Config.Anims[leftFoot and 'strideLeft' or 'strideRight']
    animState = 'stride'
    if not a or not loadDict(a.dict) then return end
    local blend = slow and 8.0 or 3.0
    TaskPlayAnim(ped, a.dict, a.clip, blend, 2.0, cfg.StrideTime, 0, 0.0, true, true, false)
    animDict, animClip = a.dict, a.clip
end

local walking = false -- S held while stopped: the ped walks with its normal on-foot movement

local function disableControls()
    if not walking then
        DisableControlAction(0, 30, true)  -- move left/right
        DisableControlAction(0, 31, true)  -- move up/down
    end
    DisableControlAction(0, 21, true)  -- sprint
    DisableControlAction(0, 22, true)  -- jump (handled here)
    DisableControlAction(0, 36, true)  -- duck
    DisableControlAction(0, 44, true)  -- cover
    DisableControlAction(0, 24, true)  -- attack
    DisableControlAction(0, 25, true)  -- aim
    DisableControlAction(0, 140, true) -- melee
    DisableControlAction(0, 141, true)
    DisableControlAction(0, 142, true)
    DisableControlAction(0, 143, true)
    DisablePlayerFiring(PlayerId(), true)
end

local function fall(ped)
    vx, vy, lastSetSpeed, slowFrames = 0.0, 0.0, 0.0, 0
    stopAnim(ped)
    SetPedToRagdoll(ped, cfg.RagdollTime, cfg.RagdollTime, 0, false, false, false)
end

local function step(ped, dt, now)
    local fwd   = IsDisabledControlPressed(0, 32)
    local brake = IsDisabledControlPressed(0, 33)
    local left  = IsDisabledControlPressed(0, 34)
    local right = IsDisabledControlPressed(0, 35)

    local speed = sqrt(vx * vx + vy * vy)
    local ratio = min(speed / cfg.MaxSpeed, 1.0)

    -- Steering: side keys carve, harder to turn at high speed.
    local turn = cfg.TurnRate * (1.0 - 0.5 * ratio) * dt
    if left then heading = heading + turn end
    if right then heading = heading - turn end
    -- Camera steering only when no side key is held: Q / D always win, even while pushing.
    if fwd and cfg.CameraSteer and not left and not right then
        local diff = ((GetGameplayCamRot(2).z - heading + 540.0) % 360.0) - 180.0
        local s = cfg.CameraTurnRate * dt
        heading = heading + max(-s, min(s, diff))
    end
    heading = heading % 360.0

    -- GTA heading: 0 = north, counter-clockwise. Forward vector:
    local h = rad(heading)
    local dx, dy = -sin(h), cos(h)

    -- S: brakes while going forward; once (almost) stopped, the ped walks back with the
    -- normal GTA on-foot movement (no glide). Only the blade height is kept.
    if brake and not fwd and (vx * dx + vy * dy) < 0.5 then
        if not walking then
            walking = true
            stopAnim(ped)
        end
        vx, vy, lastSetSpeed, slowFrames, sway = 0.0, 0.0, 0.0, 0, 0.0
        heading = GetEntityHeading(ped)
        local v = GetEntityVelocity(ped)
        local hag = GetEntityHeightAboveGround(ped)
        SetEntityVelocity(ped, v.x, v.y, max(-1.25, min(1.35, (cfg.RideHeight - hag) * 8.0)))
        return
    end
    walking = false
    local braking = brake

    -- Strides: one impulse every PushInterval while forward is held.
    local striding = now - lastPush < cfg.StrideTime
    if fwd and not brake and now - lastPush >= cfg.PushInterval then
        lastPush, striding = now, true
        vx, vy = vx + dx * cfg.PushForce, vy + dy * cfg.PushForce
        playStride(ped, sqrt(vx * vx + vy * vy) < 3.0)
        sway = leftFoot and -cfg.StrideSway or cfg.StrideSway
        leftFoot = not leftFoot
    end
    if not striding or brake then sway = 0.0 end

    -- Carving: the velocity turns toward the blades (keeps sliding if going backward).
    speed = sqrt(vx * vx + vy * vy)
    if speed > 0.05 then
        local sign = (vx * dx + vy * dy) >= 0.0 and 1.0 or -1.0
        local k = min(cfg.Grip * dt, 1.0)
        vx = vx + (dx * speed * sign - vx) * k
        vy = vy + (dy * speed * sign - vy) * k
    end

    -- Friction (much stronger while braking).
    local m = max(0.0, 1.0 - (braking and cfg.BrakeFriction or cfg.Friction) * dt)
    vx, vy = vx * m, vy * m

    speed = sqrt(vx * vx + vy * vy)
    if speed > cfg.MaxSpeed then
        local s = cfg.MaxSpeed / speed
        vx, vy, speed = vx * s, vy * s, cfg.MaxSpeed
    end

    -- Crash: we push fast but the ped barely moves = it hit something.
    local cur = GetEntityVelocity(ped)
    local actual = sqrt(cur.x * cur.x + cur.y * cur.y)
    if lastSetSpeed > cfg.CrashSpeed and actual < lastSetSpeed * 0.35 then
        slowFrames = slowFrames + 1
        if slowFrames >= 3 then return fall(ped) end
    else
        slowFrames = 0
    end

    -- Ride height: the blades lift the skater above the ice (like the original skates script),
    -- otherwise the boots sink into the ground. Springs toward RideHeight.
    -- Jump: a scripted hop (vertical speed from +JumpForce to -JumpForce over JumpTime),
    -- like the original script, so GTA never plays its fall / landing animations.
    local vz
    if now < jumpUntil then
        local t = 1.0 - (jumpUntil - now) / cfg.JumpTime
        vz = cfg.JumpForce * (1.0 - 2.0 * t)
    else
        local hag = GetEntityHeightAboveGround(ped)
        vz = max(-1.25, min(1.35, (cfg.RideHeight - hag) * 8.0))
        if IsDisabledControlJustPressed(0, 22) and now - lastJump >= cfg.JumpCooldown
            and hag < cfg.RideHeight + 0.3 then
            lastJump, jumpUntil = now, now + cfg.JumpTime
            vz = cfg.JumpForce
        end
    end

    SetEntityHeading(ped, heading)
    -- The stride sway only shows in the movement (right vector = dy, -dx), not in the momentum.
    SetEntityVelocity(ped, vx + dy * sway, vy - dx * sway, vz)
    lastSetSpeed = speed

    if braking then
        playAnim(ped, 'brake')
    elseif not striding then
        playAnim(ped, 'glide')
    end
end

local function loop()
    while Skate.active do
        local ped = PlayerPedId()
        disableControls()
        if IsPedRagdoll(ped) or IsPedGettingUp(ped) or IsPedSwimming(ped) then
            -- Fallen or in water: momentum lost.
            vx, vy, lastSetSpeed, slowFrames = 0.0, 0.0, 0.0, 0
            animState = nil
            heading = GetEntityHeading(ped)
        elseif GetGameTimer() >= jumpUntil and IsEntityInAir(ped)
            and GetEntityHeightAboveGround(ped) > cfg.RideHeight + 0.6 then
            -- Jump: keep the horizontal momentum, gravity does the rest.
            local cur = GetEntityVelocity(ped)
            SetEntityVelocity(ped, vx, vy, cur.z)
            slowFrames = 0
        else
            step(ped, min(GetFrameTime(), 0.1), GetGameTimer())
        end
        Wait(0)
    end
    local ped = PlayerPedId()
    stopAnim(ped)
    if not Skate.worn then SetPedCanLegIk(ped, true) end
    for dict in pairs(loadedDicts) do RemoveAnimDict(dict) end
    loadedDicts = {}
end

function Skate.Start()
    if Skate.active then return end
    local ped = PlayerPedId()
    local v = GetEntityVelocity(ped)
    vx, vy, heading = v.x, v.y, GetEntityHeading(ped)
    lastPush, lastJump, lastSetSpeed, slowFrames = 0, 0, 0.0, 0
    leftFoot, sway, jumpUntil, walking = true, 0.0, 0, false
    Skate.active = true
    SetPedCanLegIk(ped, false) -- the feet stay in the boots, not pulled down to the ground
    Ice.ShowHints()
    CreateThread(loop)
end

function Skate.Stop()
    if not Skate.active then return end
    Skate.active = false
    Ice.HideHints()
end

-- Skates on, off the ice (walking to / from the rink): keep the same blade height so the
-- boots never sink into the ground. Only the vertical speed is touched; walking is unchanged.
-- Runs only while the local player wears skates. (Hauteur de lame aussi hors de la glace.)
local wornGen = 0
local function wornLoop(gen)
    while Skate.worn and gen == wornGen do
        local ped = PlayerPedId()
        if not Skate.active and not IsPedInAnyVehicle(ped, false) and not IsPedRagdoll(ped)
            and not IsPedGettingUp(ped) and not IsPedSwimming(ped) and not IsPedJumping(ped)
            and not IsPedClimbing(ped) then
            local hag = GetEntityHeightAboveGround(ped)
            if hag < cfg.RideHeight + 0.35 then
                local v = GetEntityVelocity(ped)
                SetEntityVelocity(ped, v.x, v.y, max(-1.25, min(1.35, (cfg.RideHeight - hag) * 8.0)))
            end
        end
        Wait(0)
    end
    if not Skate.worn then SetPedCanLegIk(PlayerPedId(), true) end
end

--- Called by the visible skates when the local player puts them on / takes them off.
function Skate.SetWorn(on)
    if on == Skate.worn then return end
    Skate.worn = on
    if on then
        SetPedCanLegIk(PlayerPedId(), false)
        wornGen = wornGen + 1
        local gen = wornGen
        CreateThread(function() wornLoop(gen) end)
    end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    Skate.worn = false
    if Skate.active then
        Skate.active = false
        stopAnim(PlayerPedId())
        SetPedCanLegIk(PlayerPedId(), true)
    end
end)
