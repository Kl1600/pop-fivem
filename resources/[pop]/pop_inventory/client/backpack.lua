-- Sac à dos visible dans le dos (repris de wasabi_backpack, adapté à pop_inventory).
-- Rien ne tourne tant qu'aucun sac n'est porté ; avec un sac, un contrôle toutes les 500 ms
-- pour le retirer en véhicule.

local cfg = Config.BackpackProp
if not cfg then return end

local bagObj, wearing, watching = nil, false, false

local function removeBag()
  if bagObj and DoesEntityExist(bagObj) then DeleteObject(bagObj) end
  bagObj = nil
end

local function attachBag()
  if bagObj and DoesEntityExist(bagObj) then return end
  local ped = PlayerPedId()
  local hash = GetHashKey(cfg.model)
  RequestModel(hash)
  local timeout = GetGameTimer() + 3000
  while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(50) end
  if not HasModelLoaded(hash) then return end
  local c = GetEntityCoords(ped)
  bagObj = CreateObject(hash, c.x, c.y, c.z + 0.5, true, false, false)
  SetModelAsNoLongerNeeded(hash)
  AttachEntityToEntity(bagObj, ped, GetPedBoneIndex(ped, cfg.bone), cfg.offset.x, cfg.offset.y, cfg.offset.z,
    cfg.rot.x, cfg.rot.y, cfg.rot.z, true, true, false, true, 1, true)
end

-- Un sac porté qui change déjà la tenue (component 5) n'a pas besoin du prop.
local function bagFromEquipment(equipment)
  for _, item in pairs(equipment or {}) do
    local defId = type(item) == 'table' and item.defId or item
    if cfg.items[defId] then
      local meta = type(item) == 'table' and item.meta or nil
      if not (meta and meta.components and (meta.components[5] or meta.components['5'])) then return true end
    end
  end
  return false
end

local function refresh()
  local ped = PlayerPedId()
  local hide = LocalPlayer.state.charcreatorOpen
    or (cfg.hideInVehicle and IsPedInAnyVehicle(ped, false))
    or IsEntityDead(ped)
  if wearing and not hide then attachBag() else removeBag() end
end

local function watch()
  if watching then return end
  watching = true
  CreateThread(function()
    while wearing do
      refresh()
      Wait(500)
    end
    removeBag()
    watching = false
  end)
end

RegisterNetEvent('pop_inventory:client:applyEquipment', function(equipment)
  wearing = bagFromEquipment(equipment)
  if wearing then watch() else removeBag() end
end)

AddEventHandler('onResourceStop', function(res)
  if res == GetCurrentResourceName() then removeBag() end
end)
