-- pop_license : blip, moniteur PNJ (créé à l'approche), options de l'auto-école, cache « mes permis ».
-- Au repos : une seule boucle (1000 ms, 2000 ms au-delà de 200 m) pour le PNJ.

PopLicense = {
    licenses = {}, -- cache affichage seulement (§4.3) ; le serveur revérifie tout
}

local School = Config.School
local PED_POS = vector3(School.Ped.x, School.Ped.y, School.Ped.z)
local SPAWN_DIST, DESPAWN_DIST, FAR_DIST = 60.0, 80.0, 200.0

local blip, ped, targetId

--- Notification d'un refus serveur : L(err, table.unpack(args)).
function PopLicense.Error(err, args)
    Bridge.Notify(L(type(err) == 'string' and err or 'error', table.unpack(type(args) == 'table' and args or {})), 'error')
end

function PopLicense.FormatPrice(price)
    return ('%s%s'):format(Config.Currency or '', math.floor(tonumber(price) or 0))
end

function PopLicense.Has(licType)
    local lic = PopLicense.licenses[licType]
    return lic ~= nil and lic.status == 'valid'
end

function PopLicense.Refresh()
    local list = Callback.Await('pop_license:getMine')
    if type(list) == 'table' then PopLicense.licenses = list end
end

RegisterNetEvent('pop_license:client:refresh', function(list)
    if type(list) == 'table' then PopLicense.licenses = list end
end)

Bridge.OnPlayerLoaded(function()
    PopLicense.Refresh()
end)

-- Export client : affichage seulement (le serveur de l'appelant revérifie avec l'export serveur).
exports('HasLicense', function(licType)
    return PopLicense.Has(licType)
end)

------------------------------------------------------------------------
-- Blip
------------------------------------------------------------------------

CreateThread(function()
    local b = School.Blip
    blip = AddBlipForCoord(b.coords.x, b.coords.y, b.coords.z)
    SetBlipSprite(blip, b.sprite)
    SetBlipColour(blip, b.color)
    SetBlipScale(blip, b.scale)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(School.Label)
    EndTextCommandSetBlipName(blip)
end)

------------------------------------------------------------------------
-- Moniteur et options
------------------------------------------------------------------------

local function options()
    local list = {
        {
            label = L('opt_theory', PopLicense.FormatPrice(Config.Theory.Price)),
            icon = 'fa-solid fa-book',
            distance = Config.UseDistance - 0.5,
            canInteract = function() return not PopLicense.Has('theory') end,
            onSelect = function() PopLicense.StartTheory() end,
        },
    }
    local types = {}
    for licType in pairs(Config.Licenses) do types[#types + 1] = licType end
    table.sort(types)
    for _, licType in ipairs(types) do
        list[#list + 1] = {
            label = L('opt_practical_' .. licType, PopLicense.FormatPrice(Config.Licenses[licType].price)),
            icon = licType == 'bike' and 'fa-solid fa-motorcycle' or licType == 'truck' and 'fa-solid fa-truck' or 'fa-solid fa-car',
            distance = Config.UseDistance - 0.5,
            canInteract = function() return PopLicense.Has('theory') and not PopLicense.Has(licType) end,
            onSelect = function() PopLicense.StartPractical(licType) end,
        }
    end
    list[#list + 1] = {
        label = L('opt_my_licenses'),
        icon = 'fa-solid fa-id-card',
        distance = Config.UseDistance - 0.5,
        onSelect = function() PopLicense.ShowOwn() end,
    }
    return list
end

local function deletePed()
    if targetId then Bridge.Target.Remove(targetId) end
    if ped and DoesEntityExist(ped) then DeletePed(ped) end
    ped, targetId = nil, nil
end

local function spawnPed()
    local hash = joaat(School.PedModel)
    if not IsModelInCdimage(hash) then return end
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(50) end
    if not HasModelLoaded(hash) then return end
    local p = School.Ped
    ped = CreatePed(4, hash, p.x, p.y, p.z, p.w, false, true)
    SetModelAsNoLongerNeeded(hash)
    SetEntityAsMissionEntity(ped, true, true)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    targetId = Bridge.Target.AddLocalEntity(ped, options())
end

CreateThread(function()
    while true do
        local dist = #(GetEntityCoords(PlayerPedId()) - PED_POS)
        if dist < SPAWN_DIST and not ped then
            spawnPed()
        elseif dist > DESPAWN_DIST and ped then
            deletePed()
        end
        Wait(dist > FAR_DIST and 2000 or 1000)
    end
end)

------------------------------------------------------------------------
-- Commandes
------------------------------------------------------------------------

if Config.ShowCommand then
    RegisterCommand(Config.ShowCommand, function() PopLicense.ShowOwn() end, false)
    TriggerEvent('chat:addSuggestion', '/' .. Config.ShowCommand, L('cmd_show_help'))
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    deletePed()
    if blip and DoesBlipExist(blip) then RemoveBlip(blip) end
end)
