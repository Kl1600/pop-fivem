-- pop_iceskate: visible skates. Every client shows a skate under each foot of the players
-- around it who rent skates (player state bag 'pop_iceskate'). Local props only: nothing is
-- networked. One cheap pass per second; nothing happens if the model is not streamed.
--
-- Auto-calibration: the orientation of GTA foot bones is not documented. The first time the
-- local player puts skates on (standing still), we measure each foot bone's world axes, compute
-- the offset and rotation that put the skate flat under the sole and pointing forward, check the
-- result in game and keep the best. Stored in KVP, reused for every ped.
-- (Patins visibles + calibrage automatique de la fixation sous chaque pied.)

local cfg = Config.SkateProp
local attached = {} -- [serverId] = { ped, left, right }
local hash = joaat(cfg.model)
local KVP = 'pop_iceskate_calib_v3'
local calib = nil   -- { left = { offset = {x,y,z}, rotation = {x,y,z} }, right = ... }
local calibrating = false

do
    local raw = GetResourceKvpString(KVP)
    if raw then calib = json.decode(raw) end
end

local function loadModel()
    if not IsModelInCdimage(hash) then return false end
    if HasModelLoaded(hash) then return true end
    RequestModel(hash)
    local timeout = GetGameTimer() + 3000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > timeout then return false end
        Wait(0)
    end
    return true
end

-- Values for a side: automatic calibration if enabled, else config.
local function sideValues(side)
    local s = cfg[side]
    if cfg.autoCalibrate ~= false and calib and calib[side] then
        local c = calib[side]
        return vector3(c.offset[1], c.offset[2], c.offset[3]), vector3(c.rotation[1], c.rotation[2], c.rotation[3])
    end
    return s.offset, s.rotation
end

local function attachWith(obj, ped, bone, off, rot)
    AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, bone), off.x, off.y, off.z, rot.x, rot.y, rot.z,
        false, false, false, false, 2, true)
end

local function newProp(ped)
    local c = GetEntityCoords(ped)
    local obj = CreateObject(hash, c.x, c.y, c.z - 2.0, false, false, false)
    if obj == 0 then return nil end
    SetEntityCollision(obj, false, false)
    SetEntityCompletelyDisableCollision(obj, false, false)
    return obj
end

----------------------------------------------------------------------------------------------
-- Calibration math
----------------------------------------------------------------------------------------------
local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end

local function transpose(m)
    return { { m[1][1], m[2][1], m[3][1] }, { m[1][2], m[2][2], m[3][2] }, { m[1][3], m[2][3], m[3][3] } }
end

-- Decompose R = Ri(a) * Rj(b) * Rk(c) for the axis order {i, j, k} (0-based, all different).
-- Returns the angles per axis X, Y, Z in degrees.
local function decompose(R, order)
    local i, j, k = order[1] + 1, order[2] + 1, order[3] + 1
    local cyclic = (order[1] == 0 and order[2] == 1) or (order[1] == 1 and order[2] == 2) or (order[1] == 2 and order[2] == 0)
    local s = cyclic and 1 or -1
    local b = math.asin(math.max(-1, math.min(1, s * R[i][k])))
    local a = math.atan(-s * R[j][k], R[k][k])
    local c = math.atan(-s * R[i][j], R[i][i])
    local out = { 0, 0, 0 }
    out[order[1] + 1], out[order[2] + 1], out[order[3] + 1] = math.deg(a), math.deg(b), math.deg(c)
    return vector3(out[1], out[2], out[3])
end

local ORDERS = { { 0, 1, 2 }, { 0, 2, 1 }, { 1, 0, 2 }, { 1, 2, 0 }, { 2, 0, 1 }, { 2, 1, 0 } }

-- Desired skate frame for a foot of the ped (world axes + origin).
local function desiredFrame(ped, bonePos)
    local fwd = GetEntityForwardVector(ped)
    fwd = vector3(fwd.x, fwd.y, 0.0)
    local len = #fwd
    fwd = len > 0.001 and fwd / len or vector3(0.0, 1.0, 0.0)
    local up = vector3(0.0, 0.0, 1.0)
    local right = vector3(fwd.y, -fwd.x, 0.0) -- fwd x up
    local pedPos = GetEntityCoords(ped)
    local groundZ = pedPos.z - GetEntityHeightAboveGround(ped)
    local origin = vector3(bonePos.x, bonePos.y, groundZ + cfg.lift) + fwd * cfg.forwardShift
    return right, fwd, up, origin
end

-- Error between a prop's current world frame and the desired one.
local function frameError(obj, right, fwd, up, origin)
    local f, r, u, p = GetEntityMatrix(obj)
    return (1 - dot(r, right)) + (1 - dot(f, fwd)) + (1 - dot(u, up)) + #(p - origin) * 4
end

local function calibrateSide(ped, side)
    local bone = cfg[side].bone
    local probe = newProp(ped)
    if not probe then return nil end
    SetEntityAlpha(probe, 0, false)
    attachWith(probe, ped, bone, vector3(0.0, 0.0, 0.0), vector3(0.0, 0.0, 0.0))
    Wait(50)
    local bf, br, bu, bp = GetEntityMatrix(probe) -- bone world frame (forward = Y, right = X)
    local right, fwd, up, origin = desiredFrame(ped, bp)

    -- Offset in the bone frame.
    local d = origin - bp
    local off = vector3(dot(d, br), dot(d, bf), dot(d, bu))
    -- Local rotation: columns = desired axes expressed in the bone frame (X = right, Y = fwd, Z = up).
    local B = { br, bf, bu }
    local Dd = { right, fwd, up }
    local L = {}
    for row = 1, 3 do
        L[row] = {}
        for col = 1, 3 do L[row][col] = dot(Dd[col], B[row]) end
    end

    local best, bestErr = nil, math.huge
    for _, R in ipairs({ L, transpose(L) }) do
        for _, order in ipairs(ORDERS) do
            local rot = decompose(R, order)
            attachWith(probe, ped, bone, off, rot)
            Wait(0)
            Wait(0)
            local err = frameError(probe, right, fwd, up, origin)
            if err < bestErr then best, bestErr = rot, err end
        end
    end
    DeleteEntity(probe)
    if Config.Debug then
        print(('[pop_iceskate] calibration %s: error %.4f offset %.3f %.3f %.3f rotation %.1f %.1f %.1f')
            :format(side, bestErr, off.x, off.y, off.z, best.x, best.y, best.z))
    end
    if bestErr > 0.15 then return nil end
    return { offset = { off.x, off.y, off.z }, rotation = { best.x, best.y, best.z } }
end

-- Calibrate on the local player, standing still, once.
local function calibrate()
    if calibrating or cfg.autoCalibrate == false then return end
    calibrating = true
    CreateThread(function()
        local ped = PlayerPedId()
        local timeout = GetGameTimer() + 15000
        -- Wait for a neutral standing pose: no task anim, on foot, not moving.
        while GetGameTimer() < timeout do
            if not IsPedInAnyVehicle(ped, false) and not IsPedRagdoll(ped) and not Ice.IsBusy()
                and GetEntitySpeed(ped) < 0.05 and not IsEntityInAir(ped) then
                break
            end
            Wait(250)
        end
        Wait(600)
        if loadModel() then
            local l = calibrateSide(ped, 'left')
            local r = calibrateSide(ped, 'right')
            if l and r then
                calib = { left = l, right = r }
                SetResourceKvp(KVP, json.encode(calib))
                Ice.RefreshSkates()
            end
        end
        calibrating = false
    end)
end

----------------------------------------------------------------------------------------------
-- Attach / detach
----------------------------------------------------------------------------------------------
local function attachOne(ped, side)
    local obj = newProp(ped)
    if not obj then return nil end
    local off, rot = sideValues(side)
    attachWith(obj, ped, cfg[side].bone, off, rot)
    return obj
end

-- Bare feet on the local ped while skating (own clothes only, synced by the game).
local savedShoes = nil
local bareByHash = {}
for model, v in pairs(cfg.bareFeet or {}) do bareByHash[joaat(model)] = v end

local function setBareFeet(ped, on)
    if on and not savedShoes then
        local bare = bareByHash[GetEntityModel(ped)]
        if not bare then return end
        savedShoes = { GetPedDrawableVariation(ped, 6), GetPedTextureVariation(ped, 6) }
        SetPedComponentVariation(ped, 6, bare[1], bare[2], 0)
    elseif not on and savedShoes then
        SetPedComponentVariation(ped, 6, savedShoes[1], savedShoes[2], 0)
        savedShoes = nil
    end
end

local function detach(id)
    local a = attached[id]
    if not a then return end
    for _, obj in ipairs({ a.left, a.right }) do
        if obj and DoesEntityExist(obj) then DeleteEntity(obj) end
    end
    if a.ped == PlayerPedId() then
        setBareFeet(a.ped, false)
        Skate.SetWorn(false)
    end
    attached[id] = nil
end

local function attach(id, ped)
    detach(id)
    if not loadModel() then return end
    attached[id] = { ped = ped, left = attachOne(ped, 'left'), right = attachOne(ped, 'right') }
    if ped == PlayerPedId() then
        setBareFeet(ped, true)
        Skate.SetWorn(true)
        if not calib then calibrate() end
    end
end

CreateThread(function()
    while true do
        local me = PlayerPedId()
        local myPos = GetEntityCoords(me)
        local seen = {}
        for _, player in ipairs(GetActivePlayers()) do
            local id = GetPlayerServerId(player)
            local ped = GetPlayerPed(player)
            local wants = Player(id).state.pop_iceskate
                and #(GetEntityCoords(ped) - myPos) < cfg.ShowDistance
            if wants then
                seen[id] = true
                local a = attached[id]
                if not a or a.ped ~= ped or not DoesEntityExist(a.left or 0) then attach(id, ped) end
            end
        end
        for id in pairs(attached) do
            if not seen[id] then detach(id) end
        end
        if next(attached) == nil and HasModelLoaded(hash) then SetModelAsNoLongerNeeded(hash) end
        Wait(1000)
    end
end)

--- Re-attach everything with the current values.
function Ice.RefreshSkates()
    for id, a in pairs(attached) do attach(id, a.ped) end
end

--- Forget the calibration and measure again (tuning command).
function Ice.Recalibrate()
    calib = nil
    DeleteResourceKvp(KVP)
    calibrate()
end

--- Manual override from the tuning command: switches the side to manual values.
function Ice.SetSkateValues(side, off, rot)
    calib = calib or {}
    calib[side] = { offset = { off.x, off.y, off.z }, rotation = { rot.x, rot.y, rot.z } }
    SetResourceKvp(KVP, json.encode(calib))
    Ice.RefreshSkates()
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(attached) do detach(id) end
end)
