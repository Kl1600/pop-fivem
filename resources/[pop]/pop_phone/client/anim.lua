-- Animation « téléphone en main » (texte ou appel, à pied ou en voiture) et objet tenu.
-- Animation en boucle par flag (49), jamais par thread. Tout est retiré à la fermeture, à la caméra et à l'arrêt.

PhoneC = PhoneC or {}
PhoneC.Anim = {}
local A = PhoneC.Anim

local CLIPS = {
    text = { foot = { 'cellphone@', 'cellphone_text_read_base' }, car = { 'anim@cellphone@in_car@ps', 'cellphone_text_read_base' } },
    call = { foot = { 'cellphone@', 'cellphone_call_listen_base' }, car = { 'anim@cellphone@in_car@ps', 'cellphone_call_listen_base' } },
}

local prop = nil
local playing = nil -- { dict, clip }
local generation = 0

-- Attente bornée (1 s au plus) d'un chargement du jeu.
local function waitFor(isLoaded)
    local tries = 0
    while not isLoaded() and tries < 100 do
        Wait(10)
        tries = tries + 1
    end
    return isLoaded()
end

local function stopClip()
    if playing then
        StopAnimTask(PlayerPedId(), playing[1], playing[2], 1.0)
        RemoveAnimDict(playing[1])
        playing = nil
    end
end

local function removeProp()
    if prop then
        if DoesEntityExist(prop) then DeleteEntity(prop) end
        prop = nil
    end
end

--- Lance l'animation `mode` ('text' | 'call') et attache l'objet. Dans un thread (attentes bornées).
function A.Start(mode)
    generation = generation + 1
    local mine = generation
    local ped = PlayerPedId()
    local set = CLIPS[mode] or CLIPS.text
    local pick = IsPedInAnyVehicle(ped, false) and set.car or set.foot
    if not (playing and playing[1] == pick[1] and playing[2] == pick[2]) then
        stopClip()
        RequestAnimDict(pick[1])
        if waitFor(function() return HasAnimDictLoaded(pick[1]) end) and mine == generation then
            TaskPlayAnim(ped, pick[1], pick[2], 8.0, -8.0, -1, 49, 0.0, false, false, false)
            playing = { pick[1], pick[2] }
        end
    end
    if not prop and mine == generation then
        local hash = joaat(Config.Prop.model)
        RequestModel(hash)
        if waitFor(function() return HasModelLoaded(hash) end) and mine == generation then
            local c = GetEntityCoords(ped)
            local o, r = Config.Prop.offset, Config.Prop.rot
            prop = CreateObject(hash, c.x, c.y, c.z, true, false, false)
            SetEntityCollision(prop, false, false)
            AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, Config.Prop.bone),
                o.x, o.y, o.z, r.x, r.y, r.z, true, true, false, true, 1, true)
        end
        SetModelAsNoLongerNeeded(hash)
    end
    if mine ~= generation then A.Stop() end
end

--- Arrête tout (animation et objet).
function A.Stop()
    generation = generation + 1
    removeProp()
    stopClip()
end

--- Cache ou montre l'objet en main (caméra).
function A.HideProp(hidden)
    if prop and DoesEntityExist(prop) then SetEntityVisible(prop, not hidden, false) end
end

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then A.Stop() end
end)
