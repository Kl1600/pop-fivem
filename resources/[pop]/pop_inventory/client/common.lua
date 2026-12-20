-- Table commune du client pop_inventory : état et fonctions partagés entre les fichiers client/.
-- Chargé juste après bridge/client.lua (voir fxmanifest).

Inv = Inv or {}

-- FRAMEWORK DIRECT (bloc isolé) : ESX seulement si es_extended tourne, nil sinon.
-- Sert aux petits extras d'affichage d'ESX que le bridge n'a pas (KeyboardInput,
-- ShowHelpNotification, DrawMissionText) ; chaque appel a un repli natif GTA.
ESX = nil
if Bridge.Framework == 'esx' then
  local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
  if ok then ESX = obj end
end

--- Aide en haut à gauche (style ESX s'il est là, sinon native GTA).
function Inv.ShowHelp(msg)
  if ESX and ESX.ShowHelpNotification then return ESX.ShowHelpNotification(msg) end
  BeginTextCommandDisplayHelp('STRING')
  AddTextComponentSubstringPlayerName(msg)
  EndTextCommandDisplayHelp(0, false, false, -1)
end

--- Texte de mission en bas de l'écran (ESX.DrawMissionText s'il existe, sinon native GTA).
function Inv.MissionText(msg, ms)
  if ESX and ESX.DrawMissionText then return ESX.DrawMissionText(msg, ms) end
  BeginTextCommandPrint('STRING')
  AddTextComponentSubstringPlayerName(msg)
  EndTextCommandPrint(ms or 2000, true)
end

--- Joueur le plus proche (même retour qu'ESX.Game.GetClosestPlayer : id, distance ; -1 si aucun).
function Inv.GetClosestPlayer(coords)
  local ped = PlayerPedId()
  coords = coords or GetEntityCoords(ped)
  local best, bestDist = -1, -1
  for _, pid in ipairs(GetActivePlayers()) do
    local target = GetPlayerPed(pid)
    if target ~= ped then
      local d = #(coords - GetEntityCoords(target))
      if bestDist == -1 or d < bestDist then best, bestDist = pid, d end
    end
  end
  return best, bestDist
end

--- Véhicule le plus proche (même retour qu'ESX.Game.GetClosestVehicle : entité, distance ; -1 si aucun).
function Inv.GetClosestVehicle(coords)
  coords = coords or GetEntityCoords(PlayerPedId())
  local best, bestDist = -1, -1
  for _, veh in ipairs(GetGamePool('CVehicle')) do
    local d = #(coords - GetEntityCoords(veh))
    if bestDist == -1 or d < bestDist then best, bestDist = veh, d end
  end
  return best, bestDist
end

--- Notification simple du script (style d'origine : icône info, 4 s).
function Inv.Notify(message)
  Bridge.Notify({ message = message, icon = 'fas fa-info', duration = 4000 })
end

local NOTIFY_ICONS = {
  success = 'fas fa-circle-check',
  error   = 'fas fa-triangle-exclamation',
  info    = 'fas fa-circle-info',
}

--- Notification { title, message, type, duration } : icône déduite du type si absente
--- (même rendu que l'ancien pont 'notification:client:send').
function Inv.NotifyTyped(data)
  if not data.icon then data.icon = NOTIFY_ICONS[data.type or 'info'] or NOTIFY_ICONS.info end
  Bridge.Notify(data)
end
