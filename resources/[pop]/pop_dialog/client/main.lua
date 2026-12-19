-- POP Dialog : conversations avec des PNJ.
--   local choice = exports.pop_dialog:Open({ ped = entity, name = 'Marco', role = 'Vendeur', text = '…',
--       options = { { label = 'Acheter', value = 'buy' }, { label = 'Au revoir' } } })   -- bloquant : value, index ou nil
--   exports.pop_dialog:AddPed({ id, model, coords = vec4, name, role, text, options, onSelect = function(value, opt, ped) end })
--   exports.pop_dialog:RemovePed(id) / Close()
-- Aucune boucle au repos : la NUI attend un choix, le Lua attend sa réponse.

local active, cam = nil, nil
local peds = {} -- [id] = { entity, def }

local function stopCam()
    if not cam then return end
    RenderScriptCams(false, true, 400, true, false)
    DestroyCam(cam, false)
    cam = nil
end

local function startCam(ped)
    if not Config.Camera.enabled or not ped or not DoesEntityExist(ped) then return end
    local c = Config.Camera
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    local pos = GetOffsetFromEntityInWorldCoords(ped, 0.25, c.distance, c.height - 0.62 + 0.05)
    cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', pos.x, pos.y, head.z + 0.05, 0.0, 0.0, 0.0, c.fov, false, 0)
    PointCamAtCoord(cam, head.x, head.y, head.z)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 500, true, false)
end

local function finish(index)
    if not active then return end
    local a = active
    active = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    stopCam()
    if a.ped and DoesEntityExist(a.ped) then ClearPedTasks(a.ped) end
    local opt = index and a.options[index] or nil
    a.p:resolve(opt and (opt.value ~= nil and opt.value or index) or nil, opt)
end

local function Open(def)
    if active or type(def) ~= 'table' or type(def.options) ~= 'table' or #def.options == 0 then return nil end
    local opts, ui = {}, {}
    for i = 1, math.min(#def.options, 9) do
        local o = def.options[i]
        if type(o) == 'table' and type(o.label) == 'string' then
            opts[#opts + 1] = o
            ui[#ui + 1] = { label = o.label:sub(1, 90), dim = o.dim == true }
        end
    end
    if #opts == 0 then return nil end
    active = { p = promise.new(), options = opts, ped = def.ped }
    local p = active.p
    if def.ped and DoesEntityExist(def.ped) then
        TaskTurnPedToFaceEntity(def.ped, PlayerPedId(), 1500)
        TaskTurnPedToFaceEntity(PlayerPedId(), def.ped, 1500)
        startCam(def.ped)
    end
    SendNUIMessage({ action = 'open', data = {
        name = tostring(def.name or ''):sub(1, 40), role = tostring(def.role or ''):sub(1, 60),
        text = tostring(def.text or ''):sub(1, 400), options = ui,
        rtl = Locales[Config.Locale] and Locales[Config.Locale]._rtl == true,
    } })
    SetNuiFocus(true, true)
    local value, opt = Citizen.Await(p)
    return value, opt
end

-- Choix d'un PNJ ajouté : événement client, événement serveur ou fonction.
local function runOption(opt, def, ped, value)
    if not opt then return end
    if opt.event then TriggerEvent(opt.event, table.unpack(opt.args or {})) end
    if opt.serverEvent then TriggerServerEvent(opt.serverEvent, table.unpack(opt.args or {})) end
    if def.onSelect then def.onSelect(value, opt, ped) end
end

local function talk(id)
    local entry = peds[id]
    if not entry then return end
    local def = entry.def
    CreateThread(function()
        local value, opt = Open({ ped = entry.entity, name = def.name, role = def.role, text = def.text, options = def.options })
        runOption(opt, def, entry.entity, value)
    end)
end

local function RemovePed(id)
    local entry = peds[id]
    if not entry then return end
    if entry.target then Bridge.Target.Remove(entry.target) end
    if DoesEntityExist(entry.entity) then DeleteEntity(entry.entity) end
    peds[id] = nil
end

local function AddPed(def)
    if type(def) ~= 'table' or type(def.id) ~= 'string' or not def.coords or not def.model then return false end
    RemovePed(def.id)
    local model = type(def.model) == 'number' and def.model or joaat(def.model)
    if not IsModelInCdimage(model) then return false end
    RequestModel(model)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < t do Wait(50) end
    if not HasModelLoaded(model) then return false end
    local c = def.coords
    local ped = CreatePed(4, model, c.x, c.y, c.z - 1.0, c.w or 0.0, false, true)
    SetModelAsNoLongerNeeded(model)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    if def.scenario then TaskStartScenarioInPlace(ped, def.scenario, 0, true) end
    peds[def.id] = { entity = ped, def = def }
    peds[def.id].target = Bridge.Target.AddLocalEntity(ped, {
        { label = def.label or L('talk'), icon = 'fa-solid fa-comments', distance = Config.TalkDistance,
          onSelect = function() talk(def.id) end },
    })
    return true
end

exports('Open', Open)
exports('Close', function() finish(nil) end)
exports('IsOpen', function() return active ~= nil end)
exports('AddPed', AddPed)
exports('RemovePed', RemovePed)

RegisterNUICallback('choose', function(data, cb)
    cb('ok')
    local i = math.floor(tonumber(data and data.index) or 0)
    finish(i > 0 and i or nil)
end)
RegisterNUICallback('close', function(_, cb) cb('ok') finish(nil) end)

CreateThread(function()
    while not Bridge.IsLoaded() do Wait(500) end
    for _, def in ipairs(Config.Peds) do AddPed(def) end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if active then SetNuiFocus(false, false) end
    stopCam()
    for id in pairs(peds) do RemovePed(id) end
end)
