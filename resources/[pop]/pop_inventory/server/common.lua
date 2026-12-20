-- Socle du serveur pop_inventory, chargé juste après bridge/server.lua (voir fxmanifest).
-- Les fichiers server/sv_*.lua partagent leurs fonctions et leur état en globales
-- (même environnement que l'ancien chargement par server.lua) ; Inv regroupe les
-- fonctions communes ajoutées au découpage.

TabInventory = TabInventory or {}
TabInventory.resourceName = GetCurrentResourceName()

Inv = Inv or {}

-- pop_inventory est l'inventaire détecté par le bridge : pour les objets et l'argent
-- liquide, il utilise ses fonctions internes (jamais Bridge.AddItem / GetMoney('cash') ici).
-- Joueur, identifiant, job et compte bancaire passent par le Bridge.

------------------------------------------------------------------------
-- FRAMEWORK DIRECT (bloc isolé) : seulement ce que le Bridge ne couvre pas.
--   * comptes de société (esx_addonaccount / esx_society, qb-banking / qb-management) ;
--   * chef d'entreprise (grade 'boss' ESX, isboss QBCore/Qbox) ;
--   * outils admin des jobs ESX (server/sv_admin.lua, tables jobs / job_grades).
-- ESX reste nil hors ESX : tout le reste marche sans. QBCore/Qbox passent par Bridge.GetPlayer.
------------------------------------------------------------------------
ESX = nil

if Bridge.Framework == 'esx' then
  local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
  if ok then ESX = obj end
end

--- Le joueur est-il chef de son entreprise ? (ESX : grade 'boss', QBCore/Qbox : isboss)
function Inv.IsBoss(src)
  local p = Bridge.GetPlayer(src)
  if type(p) ~= 'table' then return false end
  if Bridge.Framework == 'esx' then
    return p.job ~= nil and p.job.grade_name == 'boss'
  end
  local job = p.PlayerData and p.PlayerData.job
  return type(job) == 'table' and job.isboss == true
end

--- Crédite un compte de société par son nom ('society_<job>'). fallback() si aucun
--- compte de société n'est disponible (le montant n'est jamais perdu en silence).
function Inv.AddSocietyAccountMoney(accountName, amount, reason, fallback)
  fallback = fallback or function() end
  if Bridge.Framework == 'esx' then
    if GetResourceState('esx_addonaccount') ~= 'started' then return fallback() end
    TriggerEvent('esx_addonaccount:getSharedAccount', accountName, function(account)
      if account then account.addMoney(amount) else fallback() end
    end)
    return
  end
  if Bridge.Framework == 'qbcore' or Bridge.Framework == 'qbox' then
    local jobName = tostring(accountName):gsub('^society_', '')
    if GetResourceState('qb-banking') == 'started'
      and pcall(function() exports['qb-banking']:AddMoney(jobName, amount, reason) end) then return end
    if GetResourceState('qb-management') == 'started'
      and pcall(function() exports['qb-management']:AddMoney(jobName, amount) end) then return end
  end
  fallback()
end

--- Crédite la société d'un job (ESX : compte donné par esx_society s'il existe).
function Inv.AddSocietyMoney(jobName, amount, reason, fallback)
  local accountName = 'society_' .. tostring(jobName)
  if Bridge.Framework == 'esx' and GetResourceState('esx_society') == 'started' then
    pcall(function()
      local society = exports['esx_society']:GetSociety(jobName)
      if society and society.account then accountName = society.account end
    end)
  end
  Inv.AddSocietyAccountMoney(accountName, amount, reason, fallback)
end

math.randomseed(os.time())

Stores = {}
GroundStore = { items = {}, containers = {}, itemLocations = {}, containerOwners = {} }
GroundPiles = {}
PlayerCoords = {}
PlayerGroundFocus = {}
StateSeq = {}
idCounter = 0
RemoteContainers = {}
StandbyContainers = {} -- [src] = containerId

local NOTIFY_ICONS = {
  success = 'fas fa-circle-check',
  error   = 'fas fa-triangle-exclamation',
  info    = 'fas fa-circle-info',
}

--- Notification { title, message, type, duration } : icône déduite du type si absente
--- (même rendu que l'ancien event 'notification:client:send').
function Inv.NotifyTyped(src, data)
  if not data.icon then data.icon = NOTIFY_ICONS[data.type or 'info'] or NOTIFY_ICONS.info end
  Bridge.Notify(src, data)
end
