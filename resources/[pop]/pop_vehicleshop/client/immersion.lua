-- pop_vehicleshop : immersion (direction artistique, section « Immersion »).
-- Vendeur PNJ local créé à l'approche (un seul thread Wait(1500)) et signature du contrat
-- (Bridge.Progress + porte-bloc en main). Rien n'est chargé tant que le joueur n'en a pas besoin.
-- luacheck: globals VS Immersion

Immersion = {}

local RES = GetCurrentResourceName()
local SELLER_RANGE = 60.0          -- m : le PNJ existe seulement en deçà
local SCENARIO = 'WORLD_HUMAN_CLIPBOARD'
local PROP = 'p_amb_clipboard_01'  -- porte-bloc tenu pendant la signature
local PROP_BONE = 36029            -- main gauche
local SIGN_ANIM = { dict = 'missfam4', clip = 'base', flag = 49 }

local sellers = {} -- [shopId] = { ped = entité, target = id du bridge }
local broken = {}  -- [shopId] = true : modèle introuvable, on ne réessaie pas
local prop = nil   -- porte-bloc en main pendant la signature

--- Charge un modèle (boucle bornée à 5 s). true si chargé.
local function loadModel(hash)
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(0) end
    return HasModelLoaded(hash)
end

------------------------------------------------------------------------
-- Vendeur PNJ (local, non réseau, figé, invincible, sans réaction)
------------------------------------------------------------------------

local function removeSeller(shopId)
    local s = sellers[shopId]
    if not s then return end
    sellers[shopId] = nil
    if s.target then Bridge.Target.Remove(s.target) end
    if DoesEntityExist(s.ped) then
        SetEntityAsMissionEntity(s.ped, true, true)
        DeletePed(s.ped)
    end
end

local function spawnSeller(shop)
    local cfg = shop.seller
    local hash = GetHashKey(cfg.model)
    if not IsModelInCdimage(hash) or not IsModelAPed(hash) then
        broken[shop.id] = true
        if Config.Debug then print(('[%s] seller model "%s" not found'):format(RES, tostring(cfg.model))) end
        return
    end
    if not loadModel(hash) then return end

    local c = cfg.coords
    local ped = CreatePed(4, hash, c.x, c.y, c.z - 1.0, c.w, false, false)
    SetModelAsNoLongerNeeded(hash)
    if not ped or ped == 0 then return end

    SetEntityAsMissionEntity(ped, true, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    SetPedDiesWhenInjured(ped, false)
    SetPedCanBeTargetted(ped, false)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, SCENARIO, 0, true)

    local target = Bridge.Target.AddLocalEntity(ped, {
        {
            label = L('open_shop'),
            icon = 'fas fa-car',
            distance = 2.5,
            canInteract = function() return not VS.busy end,
            onSelect = function()
                CreateThread(function() VS.OpenShop(shop) end)
            end,
        },
    })
    sellers[shop.id] = { ped = ped, target = target }
end

--- Lance l'unique thread des vendeurs (seulement si une concession en a un).
function Immersion.StartSellers()
    local list = {}
    for _, shop in ipairs(Config.Shops) do
        local s = shop.seller
        if type(s) == 'table' and type(s.model) == 'string' and s.coords then
            list[#list + 1] = { shop = shop, pos = vec3(s.coords.x, s.coords.y, s.coords.z) }
        end
    end
    if #list == 0 then return end

    CreateThread(function()
        while true do
            local pos = GetEntityCoords(PlayerPedId())
            for _, e in ipairs(list) do
                local id = e.shop.id
                local s = sellers[id]
                local near = #(pos - e.pos) < SELLER_RANGE
                if s and (not near or not DoesEntityExist(s.ped)) then
                    removeSeller(id) -- trop loin, ou supprimé par un autre script (recréé au tour suivant)
                elseif near and not s and not broken[id] then
                    spawnSeller(e.shop)
                end
            end
            Wait(1500)
        end
    end)
end

--- À l'ouverture du catalogue : le vendeur se tourne vers le joueur, puis reprend son porte-bloc.
function Immersion.FaceSeller(shop)
    local s = sellers[shop.id]
    if not s or not DoesEntityExist(s.ped) then return end
    local ped = s.ped
    FreezeEntityPosition(ped, false) -- figé, il ne pourrait pas pivoter
    ClearPedTasks(ped)
    TaskTurnPedToFaceEntity(ped, PlayerPedId(), 1000)
    SetTimeout(1200, function()
        if sellers[shop.id] ~= s or not DoesEntityExist(ped) then return end
        FreezeEntityPosition(ped, true)
        TaskStartScenarioInPlace(ped, SCENARIO, 0, true)
    end)
end

------------------------------------------------------------------------
-- Signature du contrat
------------------------------------------------------------------------

local function deleteProp()
    local p = prop
    prop = nil
    if p and DoesEntityExist(p) then
        DetachEntity(p, true, false)
        DeleteEntity(p)
    end
end

--- Geste de signature (à appeler dans un thread). true si signé, false si annulé (touche, mort).
function Immersion.Sign()
    local ped = PlayerPedId()
    local hash = GetHashKey(PROP)
    if IsModelInCdimage(hash) and loadModel(hash) then
        local c = GetEntityCoords(ped)
        prop = CreateObject(hash, c.x, c.y, c.z + 0.2, true, true, false)
        SetModelAsNoLongerNeeded(hash)
        if prop and prop ~= 0 then
            AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, PROP_BONE), 0.16, 0.08, 0.1, -130.0, -50.0, 0.0,
                true, true, false, true, 1, true)
        end
    end

    local signed = Bridge.Progress(L('progress_signing'), Config.SignDuration or 4000,
        { anim = SIGN_ANIM, canCancel = true })
    deleteProp()
    return signed == true
end

------------------------------------------------------------------------
-- Nettoyage
------------------------------------------------------------------------

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    deleteProp()
    for id in pairs(sellers) do removeSeller(id) end
end)
