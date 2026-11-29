-- Passerelles propres à chaque framework (faim, soif, déconnexion).
-- Le bridge POP ne couvre pas encore ces évènements : ils sont isolés ici et
-- n'agissent que si le framework concerné est lancé. En standalone, les autres
-- scripts utilisent les exports setFood / setWater ou les évènements hud:setFood / hud:setWater.

local function started(name)
    return GetResourceState(name) == 'started'
end

local function setNeeds(hunger, thirst)
    if hunger ~= nil then Hud.food = Hud.Clamp(hunger) end
    if thirst ~= nil then Hud.water = Hud.Clamp(thirst) end
end

-- ESX : esx_status envoie l'état toutes les secondes
AddEventHandler('esx_status:onTick', function(status)
    if type(status) ~= 'table' then return end
    for i = 1, #status do
        if status[i].name == 'hunger' then
            setNeeds(status[i].percent, nil)
        elseif status[i].name == 'thirst' then
            setNeeds(nil, status[i].percent)
        end
    end
end)

-- ESX : retour au choix du personnage
RegisterNetEvent('esx:onPlayerLogout', function()
    Hud.ready = false
end)

-- QBCore / Qbox : faim et soif dans les métadonnées du joueur
local function readQbMetadata(data)
    local meta = type(data) == 'table' and data.metadata
    if type(meta) == 'table' then setNeeds(meta.hunger, meta.thirst) end
end

RegisterNetEvent('hud:client:UpdateNeeds', function(hunger, thirst)
    if not (started('qb-core') or started('qbx_core')) then return end
    setNeeds(hunger, thirst)
end)

RegisterNetEvent('QBCore:Player:SetPlayerData', function(data)
    if not (started('qb-core') or started('qbx_core')) then return end
    readQbMetadata(data)
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    Hud.ready = false
end)

Bridge.OnPlayerLoaded(function(data)
    if Bridge.Framework == 'qbcore' or Bridge.Framework == 'qbox' then
        readQbMetadata(data or Bridge.GetPlayerData())
    end
end)
