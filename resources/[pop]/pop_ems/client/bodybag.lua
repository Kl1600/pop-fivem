-- pop_ems : housse mortuaire et morgue. Côté patient : prop attaché au corps, ped masqué, rendu
-- visible dès que la vie revient (thread Wait 1000 seulement pendant la mise en housse).
-- Côté secouriste : soins via le prop (le ped invisible peut ne pas être ciblable), zones et blips
-- des morgues (en service seulement). La réapparition est faite par pop_death (ou le secours
-- pop_ems:client:morgue, géré dans transport.lua).

local bagged = nil       -- { netId, obj } : housse sur moi
local bagTarget = nil
local morgueZones = {}
local morgueBlips = {}

local function v3(v)
    return v and vec3(v.x or 0.0, v.y or 0.0, v.z or 0.0) or vec3(0.0, 0.0, 0.0)
end

------------------------------------------------------------------------
-- Patient
------------------------------------------------------------------------

--- Sort de la housse côté local : détache le prop s'il est sur moi, rend le ped visible.
function Ems.UnbagSelf()
    local b = bagged
    bagged = nil
    local ped = PlayerPedId()
    if b and b.obj and DoesEntityExist(b.obj) and IsEntityAttachedToEntity(b.obj, ped) then
        DetachEntity(b.obj, true, false)
    end
    SetEntityVisible(ped, true, false)
end

function Ems.IsBagged()
    return bagged ~= nil
end

-- Thread Wait(1000) tant que je suis en housse : retour à la vie = visible et prop détaché.
local function watchBag(b)
    CreateThread(function()
        while bagged == b do
            Wait(1000)
            if bagged ~= b then break end
            local ped = PlayerPedId()
            if not Ems.IsLocalDead() and not IsEntityDead(ped) then
                Ems.UnbagSelf()
                break
            end
            if IsEntityVisible(ped) then SetEntityVisible(ped, false, false) end
            SetEntityLocallyVisible(ped)
        end
    end)
end

RegisterNetEvent('pop_ems:client:bodybag', function(netId)
    if netId == false then return Ems.UnbagSelf() end
    if math.type(netId) ~= 'integer' then return end
    local cfg = Ems.EquipConfig('bodybag') or {}
    local obj = Ems.WaitEntity(netId, 3000)
    local ped = PlayerPedId()
    if obj and Ems.RequestControl(obj, 1000) then
        local pos, rot = v3(cfg.pos), v3(cfg.rot)
        AttachEntityToEntity(obj, ped, 0, pos.x, pos.y, pos.z, rot.x, rot.y, rot.z,
            false, false, false, false, 2, true)
    end
    SetEntityVisible(ped, false, false)
    SetEntityLocallyVisible(ped)
    Ems.Sound('zip')
    local first = bagged == nil
    bagged = { netId = netId, obj = obj }
    if first then watchBag(bagged) end
end)

------------------------------------------------------------------------
-- Secouriste : soins via le prop, morgues
------------------------------------------------------------------------

local function careFromBag(obj)
    local s = Ems.EquipState(obj)
    local ped = s and Ems.PedOfServerId(s.patient)
    if not ped then return Bridge.Notify(L('no_patient'), 'error') end
    if Ems.OpenCare then Ems.OpenCare(ped) end
end

local function dropAtMorgue(index)
    local ok, data, extra = Ems.Request('pop_ems:morgue', index)
    if not ok then return Ems.NotifyError(data, extra) end
    -- Le brancard poussé est supprimé par le serveur : le thread de poussée (equipment.lua) le
    -- voit disparaître et lâche côté local. Le serveur notifie morgue_done.
end

local function addMorgueBlips()
    local cfg = Config.Blips and Config.Blips.morgue
    if not cfg or #morgueBlips > 0 then return end
    for _, m in ipairs(Config.Morgues or {}) do
        local c = v3(m.coords)
        local blip = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(blip, cfg.sprite)
        SetBlipColour(blip, cfg.color)
        SetBlipScale(blip, cfg.scale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(m.label or '')
        EndTextCommandSetBlipName(blip)
        morgueBlips[#morgueBlips + 1] = blip
    end
end

local function removeMorgueBlips()
    for _, blip in ipairs(morgueBlips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
    morgueBlips = {}
end

local function addTargets()
    local cfg = Ems.EquipConfig('bodybag')
    if not cfg or cfg.enabled ~= true then return end

    if not bagTarget and #Ems.EquipModels('bodybag') > 0 then
        bagTarget = Bridge.Target.AddModel(Ems.EquipModels('bodybag'), {
            {
                label = L('target_care'), icon = 'fas fa-kit-medical', distance = Config.Distances.interact,
                canInteract = function(obj)
                    if not Ems.onDuty then return false end
                    local s = Ems.EquipState(obj)
                    return s ~= nil and s.kind == 'bodybag' and s.patient ~= nil
                end,
                onSelect = function(obj) CreateThread(function() careFromBag(obj) end) end,
            },
        })
    end

    if #morgueZones == 0 then
        for i, m in ipairs(Config.Morgues or {}) do
            local id = ('pop_ems_morgue_%d'):format(i)
            Bridge.Target.AddBoxZone(id, m.coords, vec3(2.0, 2.0, 2.0), 0.0, {
                {
                    label = L('target_morgue'), icon = 'fas fa-house-medical', distance = Config.Distances.zone,
                    canInteract = function() return Ems.onDuty end,
                    onSelect = function() CreateThread(function() dropAtMorgue(i) end) end,
                },
            })
            morgueZones[#morgueZones + 1] = id
        end
    end
    addMorgueBlips()
end

local function removeTargets()
    if bagTarget then Bridge.Target.Remove(bagTarget) end
    bagTarget = nil
    for _, id in ipairs(morgueZones) do Bridge.Target.Remove(id) end
    morgueZones = {}
    removeMorgueBlips()
end

Ems.OnDuty(function(state)
    if state then addTargets() else removeTargets() end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removeMorgueBlips()
    if bagged then Ems.UnbagSelf() end
end)
