-- Jeter un objet au sol : le client pose tout de suite le prop chez lui (objet local, non réseau),
-- au bon endroit sur le sol. Il envoie cet endroit au serveur, qui vérifie (objet possédé, place,
-- distance de 3 m au plus) et crée le vrai tas visible par tous (utility_lib). Dès que le vrai prop
-- est là, ou au bout de 4 s si le serveur a refusé, l'aperçu local est supprimé.

local previews = {}

local function findItemDef(data)
  local st = Inv.currentState
  if not st then return nil end
  if data.fromType == 'equipment' then
    local it = st.equipment and (st.equipment[data.slot] or st.equipment[tostring(data.slot)])
    return it and it.defId
  end
  local c = st.containers and data.containerId and st.containers[data.containerId]
  local it = c and c.items and (c.items[data.slot] or c.items[tostring(data.slot)])
  return it and it.defId
end

local function propFor(defId)
  local props = Config.GroundProps or {}
  return (defId and props[defId]) or props.default or 'prop_paper_box_02'
end

-- Renvoie l'endroit exact où l'objet est posé (table x, y, z) ou nil.
function Inv.GroundPreview(data)
  local ped = PlayerPedId()
  if IsPedInAnyVehicle(ped, false) then return nil end
  local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.8, 0.0)
  local found, z = GetGroundZFor_3dCoord(pos.x, pos.y, pos.z + 1.0, false)
  if not found or math.abs(z - pos.z) > 2.0 then z = pos.z - 0.95 end
  local spot = { x = pos.x, y = pos.y, z = z }

  local model = joaat(propFor(findItemDef(data)))
  if not IsModelInCdimage(model) then return spot end
  CreateThread(function()
    RequestModel(model)
    local t = GetGameTimer() + 1000
    while not HasModelLoaded(model) and GetGameTimer() < t do Wait(0) end
    if not HasModelLoaded(model) then return end
    local obj = CreateObjectNoOffset(model, spot.x, spot.y, spot.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    PlaceObjectOnGroundProperly(obj)
    SetEntityHeading(obj, GetEntityHeading(ped))
    FreezeEntityPosition(obj, true)
    SetEntityCollision(obj, false, false)
    previews[#previews + 1] = obj
    -- Attend le vrai prop (même modèle, à moins de 1,5 m) ou 4 s au plus.
    local limit = GetGameTimer() + 4000
    while GetGameTimer() < limit do
      Wait(150)
      local other = GetClosestObjectOfType(spot.x, spot.y, spot.z, 1.5, model, false, false, false)
      if other ~= 0 and other ~= obj then break end
    end
    if DoesEntityExist(obj) then DeleteEntity(obj) end
    for i = #previews, 1, -1 do if previews[i] == obj then table.remove(previews, i) end end
  end)
  return spot
end

AddEventHandler('onResourceStop', function(res)
  if res ~= GetCurrentResourceName() then return end
  for _, obj in ipairs(previews) do
    if DoesEntityExist(obj) then DeleteEntity(obj) end
  end
end)
