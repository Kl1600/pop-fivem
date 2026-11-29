-- pop_impound, client : gestes (animation, objets en main, feux de la dépanneuse, son)
-- autour de Bridge.Progress. Tout est chargé au moment du geste et libéré ensuite.

Gesture = {}

local MODEL_TIMEOUT = 1000   -- ms, chargement d'un objet (sinon geste sans objet)
local FACE_TIME = 800        -- ms, le joueur se tourne vers sa cible
local CONTROL_TIMEOUT = 1000 -- ms, contrôle réseau de la dépanneuse pour les feux

-- Positions et rotations à ajuster en jeu.
local GESTURES = {
    ticket = {
        anim = { dict = 'amb@medic@standing@timeofdeath@base', clip = 'base', flag = 49 },
        props = {
            { model = 'prop_notepad_01', bone = 18905, pos = vec3(0.10, 0.02, 0.05), rot = vec3(10.0, 0.0, 0.0) },
            { model = 'prop_pencil_01', bone = 58866, pos = vec3(0.11, -0.02, 0.001), rot = vec3(-120.0, 0.0, 0.0) },
        },
    },
    remote = {
        anim = { dict = 'anim@mp_player_intmenu@key_fob@', clip = 'fob_click', flag = 49 },
        props = {
            { model = 'p_car_keys_01', bone = 57005, pos = vec3(0.11, 0.03, -0.03), rot = vec3(-90.0, 0.0, 0.0) },
        },
        sound = 'beep',
    },
    pay_cash = {
        anim = { dict = 'mp_common', clip = 'givetake1_a', flag = 48 },
        props = {
            { model = 'prop_anim_cash_note', bone = 57005, pos = vec3(0.12, 0.03, -0.02), rot = vec3(0.0, 0.0, 0.0) },
        },
    },
    pay_bank = {
        anim = { dict = 'mp_common', clip = 'givetake1_a', flag = 48 },
        props = {
            { model = 'prop_cs_credit_card', bone = 57005, pos = vec3(0.12, 0.03, -0.02), rot = vec3(0.0, 0.0, 0.0) },
        },
    },
}

local running = false
local activeProps = {}  -- objets locaux en main pendant le geste
local activeLights = nil -- { tow, indicators, siren } : état d'origine des feux

------------------------------------------------------------------------
-- Son (NUI)
------------------------------------------------------------------------

function Gesture.Sound(name)
    local volume = tonumber(Config.SoundVolume) or 0
    if volume <= 0 then return end
    SendNUIMessage({ action = 'sound', name = name, volume = volume })
end

------------------------------------------------------------------------
-- Objets en main
------------------------------------------------------------------------

local function loadModel(hash)
    if not IsModelInCdimage(hash) then return false end
    RequestModel(hash)
    local limit = GetGameTimer() + MODEL_TIMEOUT
    while not HasModelLoaded(hash) do
        if GetGameTimer() >= limit then return false end
        Wait(10)
    end
    return true
end

local function attachProps(ped, list)
    local pos = GetEntityCoords(ped)
    for _, p in ipairs(list or {}) do
        local hash = joaat(p.model)
        if loadModel(hash) then
            local obj = CreateObject(hash, pos.x, pos.y, pos.z + 0.2, false, false, false)
            if obj ~= 0 then
                SetEntityCollision(obj, false, false)
                AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, p.bone), p.pos.x, p.pos.y, p.pos.z,
                    p.rot.x, p.rot.y, p.rot.z, true, true, false, true, 1, true)
                activeProps[#activeProps + 1] = { obj = obj, hash = hash }
            else
                SetModelAsNoLongerNeeded(hash)
            end
        end
    end
end

local function removeProps()
    for _, p in ipairs(activeProps) do
        if DoesEntityExist(p.obj) then
            DetachEntity(p.obj, true, false)
            DeleteEntity(p.obj)
        end
        SetModelAsNoLongerNeeded(p.hash)
    end
    activeProps = {}
end

------------------------------------------------------------------------
-- Feux de la dépanneuse (détresse + gyrophares muets)
------------------------------------------------------------------------

local function lightsOn(tow)
    if not Config.Tow.Beacons or not tow or not DoesEntityExist(tow) then return end
    if not Vehicle.RequestControl(tow, CONTROL_TIMEOUT) then return end
    local state = { tow = tow, indicators = math.tointeger(GetVehicleIndicatorLights(tow)) or 0, siren = IsVehicleSirenOn(tow) }
    activeLights = state
    SetVehicleIndicatorLights(tow, 0, true)
    SetVehicleIndicatorLights(tow, 1, true)
    if not state.siren then
        SetVehicleHasMutedSirens(tow, true)
        SetVehicleSiren(tow, true)
    end
end

local function lightsOff()
    local state = activeLights
    activeLights = nil
    if not state or not DoesEntityExist(state.tow) then return end
    local tow = state.tow
    if not NetworkHasControlOfEntity(tow) then NetworkRequestControlOfEntity(tow) end
    -- GetVehicleIndicatorLights : 1 = gauche, 2 = droite ; SetVehicleIndicatorLights : 1 = gauche, 0 = droite.
    SetVehicleIndicatorLights(tow, 1, state.indicators & 1 ~= 0)
    SetVehicleIndicatorLights(tow, 0, state.indicators & 2 ~= 0)
    if not state.siren then
        SetVehicleSiren(tow, false)
        SetVehicleHasMutedSirens(tow, false)
    end
end

------------------------------------------------------------------------
-- Geste
------------------------------------------------------------------------

--- Joue un geste. opts = { face = entité à regarder, tow = dépanneuse (feux) }.
--- Renvoie true si terminé, false si annulé ou refusé.
function Gesture.Run(name, label, duration, opts)
    local g = GESTURES[name]
    if not g or running or Bridge.IsBusy() then return false end
    opts = opts or {}
    running = true

    local ped = PlayerPedId()
    if opts.face and DoesEntityExist(opts.face) then
        TaskTurnPedToFaceEntity(ped, opts.face, FACE_TIME)
        Wait(FACE_TIME)
    end

    attachProps(ped, g.props)
    if opts.tow then lightsOn(opts.tow) end
    if g.sound then Gesture.Sound(g.sound) end

    local ok, done = pcall(Bridge.Progress, label, duration, { anim = g.anim })

    removeProps()
    lightsOff()
    running = false
    return ok and done == true
end

function Gesture.IsRunning()
    return running
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removeProps()
    lightsOff()
end)
