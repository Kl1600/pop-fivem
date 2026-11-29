-- luacheck: globals Mech
-- Gestes : animation + objet en main + objet au sol + porte du véhicule, et sons NUI.
-- Tout est chargé au moment de l'action (2 s max) et libéré à la fin. Purement visuel.

local RES = GetCurrentResourceName()
local LOAD_TIMEOUT = 2000
local PICKUP = { dict = 'pickup_object', clip = 'pickup_low', duration = 800 }

-- Offsets à ajuster en jeu. prop = objet en main ; ground = objet posé au sol.
local GESTURES = {
    duty = {
        dict = 'missfam4', clip = 'base', flag = 49, duration = 2000,
        prop = { model = 'p_amb_clipboard_01', bone = 36029, pos = vec3(0.16, 0.08, 0.1), rot = vec3(-130.0, -50.0, 0.0) },
    },
    counter = {
        dict = 'mp_common', clip = 'givetake1_a', flag = 48, duration = 1500,
        prop = { model = 'prop_cs_cardbox_01', bone = 28422, pos = vec3(0.0, -0.08, -0.15), rot = vec3(0.0, 0.0, 0.0) },
    },
    tablet = {
        dict = 'amb@code_human_in_bus_passenger_idles@female@tablet@base', clip = 'base', flag = 49,
        prop = { model = 'prop_cs_tablet', bone = 60309, pos = vec3(0.03, 0.002, -0.0), rot = vec3(10.0, 160.0, 0.0) },
        door = 0, endSound = 'beep',
    },
    engine = {
        dict = 'mini@repair', clip = 'fixing_a_player', flag = 1,
        prop = { model = 'prop_cs_wrench', bone = 57005, pos = vec3(0.12, 0.04, -0.02), rot = vec3(-100.0, 0.0, -10.0) },
        ground = 'prop_tool_box_04', door = 4, sound = 'ratchet',
    },
    battery = {
        dict = 'mini@repair', clip = 'fixing_a_player', flag = 1,
        prop = { model = 'prop_cs_wrench', bone = 57005, pos = vec3(0.12, 0.04, -0.02), rot = vec3(-100.0, 0.0, -10.0) },
        ground = 'prop_car_battery_01', door = 4, sound = 'ratchet',
    },
    body = {
        dict = 'amb@world_human_welding@male@base', clip = 'base', flag = 1,
        prop = { model = 'prop_weld_torch', bone = 28422, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
        ground = 'prop_tool_box_04', sound = 'weld',
    },
    tyre = {
        dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', clip = 'machinic_loop_mechandplayer', flag = 1,
        prop = { model = 'prop_cs_wrench', bone = 57005, pos = vec3(0.12, 0.04, -0.02), rot = vec3(-100.0, 0.0, -10.0) },
        ground = 'prop_wheel_tyre', atWheel = true, sound = 'ratchet',
    },
    tank = {
        dict = 'mini@repair', clip = 'fixing_a_ped', flag = 1,
        prop = { model = 'prop_cs_wrench', bone = 57005, pos = vec3(0.12, 0.04, -0.02), rot = vec3(-100.0, 0.0, -10.0) },
        ground = 'prop_tool_box_04', sound = 'ratchet',
    },
}

local active = nil -- { name, dict, clip, hand, ground, models = {}, veh, door, closeDoor, loopSound }

------------------------------------------------------------------------
-- Sons (NUI, joueur local seulement)
------------------------------------------------------------------------

--- Mech.Sound(name, loop) joue web/sounds/<name>.ogg ; Mech.Sound(nil) arrête le son en boucle.
function Mech.Sound(name, loop)
    if not name then
        SendNUIMessage({ action = 'sound:stop' })
        return
    end
    local volume = tonumber(Config.SoundVolume) or 0.0
    if volume <= 0.0 then return end
    SendNUIMessage({ action = 'sound:play', name = name, volume = math.min(volume, 1.0), loop = loop == true })
end

------------------------------------------------------------------------
-- Chargement
------------------------------------------------------------------------

local function loadDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    if not DoesAnimDictExist(dict) then return false end
    RequestAnimDict(dict)
    local limit = GetGameTimer() + LOAD_TIMEOUT
    while not HasAnimDictLoaded(dict) and GetGameTimer() < limit do Wait(10) end
    return HasAnimDictLoaded(dict)
end

local function loadModel(model)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local limit = GetGameTimer() + LOAD_TIMEOUT
    while not HasModelLoaded(hash) and GetGameTimer() < limit do Wait(10) end
    return HasModelLoaded(hash) and hash or nil
end

local function deleteEntity(entity)
    if entity and DoesEntityExist(entity) then
        if IsEntityAttached(entity) then DetachEntity(entity, true, false) end
        SetEntityAsMissionEntity(entity, true, true)
        DeleteEntity(entity)
    end
end

-- Position de l'objet au sol : 0,5 m à droite du joueur, ou 0,6 m vers l'extérieur de la roue.
local function groundPosition(ped, g, veh, wheel)
    if g.atWheel and veh and DoesEntityExist(veh) and wheel then
        local bone = GetEntityBoneIndexByName(veh, Mech.WHEEL_BONES[wheel] or '')
        if bone ~= -1 then
            local w = GetWorldPositionOfEntityBone(veh, bone)
            local l = GetOffsetFromEntityGivenWorldCoords(veh, w.x, w.y, w.z)
            local side = l.x >= 0.0 and 1.0 or -1.0
            return GetOffsetFromEntityInWorldCoords(veh, l.x + side * 0.6, l.y, l.z)
        end
    end
    return GetOffsetFromEntityInWorldCoords(ped, 0.5, 0.0, 0.0)
end

------------------------------------------------------------------------
-- Gestes
------------------------------------------------------------------------

Mech.Gesture = {}

--- Durée fixe d'un geste (duty, counter), sinon nil.
function Mech.Gesture.Duration(name)
    return GESTURES[name] and GESTURES[name].duration
end

--- Son joué à la fin d'un geste (tablette : beep), sinon nil.
function Mech.Gesture.EndSound(name)
    return GESTURES[name] and GESTURES[name].endSound
end

--- Nom du geste en cours, sinon nil.
function Mech.Gesture.Current()
    return active and active.name
end

--- Lance un geste. veh / wheel facultatifs (porte, pneu au sol). À appeler dans un thread.
function Mech.Gesture.Play(name, veh, wheel)
    local g = GESTURES[name]
    if not g then return false end
    if active then Mech.Gesture.Stop(false) end

    local ped = PlayerPedId()
    local state = { name = name, models = {}, veh = veh }
    active = state

    -- Animation (geste joué sans elle si introuvable).
    if loadDict(g.dict) and active == state then
        state.dict, state.clip = g.dict, g.clip
        TaskPlayAnim(ped, g.dict, g.clip, 3.0, 3.0, -1, g.flag, 0.0, false, false, false)
    end

    local coords = GetEntityCoords(ped)

    -- Objet en main.
    if g.prop then
        local hash = loadModel(g.prop.model)
        if hash and active == state then
            state.models[#state.models + 1] = hash
            local obj = CreateObject(hash, coords.x, coords.y, coords.z + 0.2, true, true, false)
            SetEntityCollision(obj, false, false)
            local p, r = g.prop.pos, g.prop.rot
            AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, g.prop.bone),
                p.x, p.y, p.z, r.x, r.y, r.z, true, true, false, true, 1, true)
            state.hand = obj
        elseif hash then
            SetModelAsNoLongerNeeded(hash)
        end
    end

    -- Objet posé au sol.
    if g.ground then
        local hash = loadModel(g.ground)
        if hash and active == state then
            state.models[#state.models + 1] = hash
            local pos = groundPosition(ped, g, veh, wheel)
            local obj = CreateObject(hash, pos.x, pos.y, pos.z, true, true, false)
            SetEntityHeading(obj, GetEntityHeading(ped))
            PlaceObjectOnGroundProperly(obj)
            FreezeEntityPosition(obj, true)
            state.ground = obj
        elseif hash then
            SetModelAsNoLongerNeeded(hash)
        end
    end

    -- Porte (contrôle réseau 500 ms max, sinon ouverture locale).
    if g.door and veh and DoesEntityExist(veh) and GetIsDoorValid(veh, g.door) and active == state then
        state.door = g.door
        state.closeDoor = GetVehicleDoorAngleRatio(veh, g.door) < 0.1
        if state.closeDoor then
            Mech.RequestControl(veh, 500)
            SetVehicleDoorOpen(veh, g.door, false, false)
        end
    end

    if g.sound and active == state then
        state.loopSound = true
        Mech.Sound(g.sound, true)
    end
    return true
end

--- Referme la porte ouverte par le geste (seulement si elle était fermée avant).
function Mech.Gesture.CloseDoor()
    local s = active
    if not s or not s.door then return end
    if s.closeDoor and s.veh and DoesEntityExist(s.veh) then
        if not NetworkHasControlOfEntity(s.veh) then NetworkRequestControlOfEntity(s.veh) end
        SetVehicleDoorShut(s.veh, s.door, false)
    end
    s.door = nil
end

--- Arrête le geste. pickup = ramasser l'objet au sol (anim 800 ms, à appeler dans un thread).
function Mech.Gesture.Stop(pickup)
    local s = active
    if not s then return end
    active = nil
    local ped = PlayerPedId()

    if s.loopSound then Mech.Sound(nil) end
    if s.dict then StopAnimTask(ped, s.dict, s.clip, 1.0) end
    deleteEntity(s.hand)

    if s.ground and DoesEntityExist(s.ground) and pickup and not IsEntityDead(ped) then
        if loadDict(PICKUP.dict) then
            TaskTurnPedToFaceEntity(ped, s.ground, 300)
            Wait(300)
            TaskPlayAnim(ped, PICKUP.dict, PICKUP.clip, 8.0, -8.0, PICKUP.duration, 0, 0.0, false, false, false)
            Wait(PICKUP.duration)
            StopAnimTask(ped, PICKUP.dict, PICKUP.clip, 1.0)
            RemoveAnimDict(PICKUP.dict)
        end
    end
    deleteEntity(s.ground)

    -- Porte : refermée seulement si elle était fermée avant.
    if s.door and s.closeDoor and s.veh and DoesEntityExist(s.veh) then
        SetVehicleDoorShut(s.veh, s.door, false)
    end

    if s.dict then RemoveAnimDict(s.dict) end
    for _, hash in ipairs(s.models) do SetModelAsNoLongerNeeded(hash) end
end

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    local s = active
    active = nil
    if not s then return end
    if s.dict then StopAnimTask(PlayerPedId(), s.dict, s.clip, 1.0) end
    deleteEntity(s.hand)
    deleteEntity(s.ground)
    if s.door and s.closeDoor and s.veh and DoesEntityExist(s.veh) then
        SetVehicleDoorShut(s.veh, s.door, false)
    end
    for _, hash in ipairs(s.models) do SetModelAsNoLongerNeeded(hash) end
end)
