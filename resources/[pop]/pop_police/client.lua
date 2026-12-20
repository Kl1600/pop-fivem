-- POP Police : dispatch F10, côté client. Données joueur et job via Bridge (ESX, QBCore, Qbox, standalone).

local isPolice = false
local onDuty = false
local uiOpen = false
local muted = false

-- ============================
-- DÉCLARATION DES TABLES (Globales au fichier)
-- ============================
local vehicleBlips = {}
local callBlips = {}
local callRadiusBlips = {} -- zones rouges des tirs
local patrolVehicleBlips = {}
local activeCalls = {} -- appels actifs (blips dynamiques)
local globalOfficerStates = {}
local routeCallId = nil
local currentPatrolVehNet = nil
local lastPatrolVehCoords = nil -- dernière position connue de la voiture de patrouille
local createCallBlip -- déclaration anticipée (utilisée par fullSync)

local PlayerPedId, GetEntityCoords, DoesBlipExist, SetBlipCoords = PlayerPedId, GetEntityCoords, DoesBlipExist, SetBlipCoords
local DisableControlAction, Wait = DisableControlAction, Wait
local uiToken = 0 -- thread de blocage des contrôles : un seul à la fois, seulement UI ouverte

-- ============================
-- NETTOYAGE DES BLIPS
-- ============================
local function ClearAllPoliceBlips()
  for _, b in pairs(vehicleBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
  for _, b in pairs(patrolVehicleBlips) do if b and b.blip and DoesBlipExist(b.blip) then RemoveBlip(b.blip) end end
  for _, b in pairs(callBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
  for _, b in pairs(callRadiusBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end

  vehicleBlips = {}
  patrolVehicleBlips = {}
  callBlips = {}
  callRadiusBlips = {}
  activeCalls = {}
  globalOfficerStates = {}
end

-- ============================
-- VÉRIFICATION DU JOB
-- ============================
local function isPoliceJob(name)
  if Config.DevMode then return true end
  -- Groupe admin : exposé côté client par ESX seulement (affichage, le serveur revérifie).
  local pd = Bridge.GetPlayerData()
  if pd and (pd.group == 'admin' or pd.group == 'superadmin') then return true end
  if not name then return false end
  for _, j in ipairs(Config.PoliceJobs) do
    if name == j then return true end
  end
  return false
end

-- Nom du personnage : ESX (firstName / lastName), QBCore / Qbox (charinfo).
local function characterName(pd)
  if type(pd.charinfo) == 'table' then
    return ('%s %s'):format(pd.charinfo.firstname or '', pd.charinfo.lastname or '')
  end
  return (pd.firstName or '') .. ' ' .. (pd.lastName or '')
end

-- ============================
-- UI OPEN / CLOSE
-- ============================
-- Contrôles bloqués pendant que l'UI garde l'entrée jeu (SetNuiFocusKeepInput) :
-- regard, armes, mêlée, roues d'armes et de radio.
local BLOCKED_CONTROLS = {
  1, 2, 24, 25, 257, 263, 140, 142, 143, 37, 44, 14, 15, 16, 17,
  81, 82, 99, 100, 115, 116, 261, 262, 85,
}

-- Thread Wait(0) seulement tant que l'UI est ouverte (aucune boucle au repos).
local function startControlBlock()
  uiToken = uiToken + 1
  local token = uiToken
  CreateThread(function()
    local n = #BLOCKED_CONTROLS
    while uiOpen and token == uiToken do
      for i = 1, n do DisableControlAction(0, BLOCKED_CONTROLS[i], true) end
      Wait(0)
    end
  end)
end

local function openUI()
  if not isPolice then return end
  uiOpen = true
  local pd = Bridge.GetPlayerData() or {}
  local job = Bridge.GetJob()
  local jobName = (Config.DevMode and Config.DevJob) or job.name or ''
  local deptName = (Config.DeptNames and (Config.DeptNames[jobName] or Config.DeptNames['default'])) or 'LSPD'

  local me = {
    id        = GetPlayerServerId(PlayerId()),
    name      = characterName(pd),
    callsign  = GetResourceKvpString('pop_police:callsign') or '',
    situation = GetResourceKvpString('pop_police:situation') or 'N/A',
    matricule = GetResourceKvpString('pop_police:matricule') or '',
    grade     = (function()
      for _, j in ipairs(Config.PoliceJobs) do
        if job.name == j then return job.gradeLabel or '' end
      end
      return (Config.DevMode and Config.DevGrade) or ''
    end)(),
    patrol    = nil,
  }

  local pt = GetResourceKvpString('pop_police:patrolType')
  -- Ne charge le KVP que si le joueur est activement en service
  if onDuty and pt and pt ~= '' then
    me.patrol = {
      type     = pt,
      sector   = GetResourceKvpString('pop_police:patrolSector') or '',
      callsign = me.callsign,
    }
  end

  SetNuiFocus(true, true)
  SetNuiFocusKeepInput(true)
  startControlBlock()
  SendNUIMessage({
    action      = 'open',
    duty        = onDuty,
    muted       = muted,
    situations  = Config.SituationCodes,
    levels      = Config.BackupLevels,
    backupKey   = GetResourceKvpString('pop_police:backupKey') or Config.DefaultBackupKey,
    deptName    = deptName,
    grades      = Config.Grades,
    theme       = Config.Theme,
    me          = me,
  })
  TriggerServerEvent('pop_police:requestSync')
end

local function closeUI()
  uiOpen = false
  SetNuiFocus(false, false)
  SetNuiFocusKeepInput(false)
  SendNUIMessage({ action = 'close' })
end

RegisterCommand('police', function()
  if uiOpen then closeUI() else openUI() end
end, false)
RegisterKeyMapping('police', 'Ouvrir Dispatch Police', 'keyboard', Config.OpenKey)

-- ============================
-- INITIALISATION (connexion, changement de job, redémarrage à chaud)
-- ============================
-- Appelé tout de suite si le personnage est déjà chargé (ensure à chaud).
Bridge.OnPlayerLoaded(function(pd)
  local name = type(pd) == 'table' and type(pd.job) == 'table' and pd.job.name or Bridge.GetJob().name
  isPolice = isPoliceJob(name)
end)

Bridge.OnJobUpdate(function(job)
  isPolice = isPoliceJob(job and job.name)
  if not isPolice then
    onDuty = false
    ClearAllPoliceBlips() -- [SÉCURITÉ] Nettoyage de la carte
    if uiOpen then closeUI() end
  end
end)

-- ============================
-- NUI CALLBACKS
-- ============================
RegisterNUICallback('addWantedVehicle', function(data, cb)
  TriggerServerEvent('pop_police:addWantedVehicle', data)
  cb(1)
end)

RegisterNUICallback('removeWantedVehicle', function(data, cb)
  TriggerServerEvent('pop_police:removeWantedVehicle', data and data.id)
  cb(1)
end)

RegisterNUICallback('addWantedCitizen', function(data, cb)
  TriggerServerEvent('pop_police:addWantedCitizen', data)
  cb(1)
end)

RegisterNUICallback('removeWantedCitizen', function(data, cb)
  TriggerServerEvent('pop_police:removeWantedCitizen', data and data.id)
  cb(1)
end)

RegisterNUICallback('close', function(_, cb)
  closeUI(); cb({ ok = true })
end)

RegisterNUICallback('keepInput', function(data, cb)
  SetNuiFocusKeepInput(data and data.keep == true)
  cb({ ok = true })
end)

RegisterNUICallback('toggleDuty', function(data, cb)
  onDuty = data and data.state == true
  TriggerServerEvent('pop_police:setDuty', onDuty)
  cb({ ok = true, duty = onDuty })
end)

RegisterNUICallback('toggleMute', function(data, cb)
  muted = data and data.state == true
  cb({ ok = true, muted = muted })
end)

RegisterNUICallback('setCallsign', function(data, cb)
  local cs = (data and data.callsign) or ''
  SetResourceKvp('pop_police:callsign', cs)
  TriggerServerEvent('pop_police:setCallsign', cs)
  cb({ ok = true })
end)

RegisterNUICallback('setSituation', function(data, cb)
  local code = (data and data.code) or '10-8'
  SetResourceKvp('pop_police:situation', code)
  TriggerServerEvent('pop_police:setSituation', code)
  cb({ ok = true })
end)

RegisterNetEvent('pop_police:syncSituation', function(code)
  SetResourceKvp('pop_police:situation', code)
  SendNUIMessage({ action = 'syncSituation', code = code })
end)

RegisterNUICallback('setRadio', function(data, cb)
  local radio = (data and data.radio) or ''
  SetResourceKvp('pop_police:patrolRadio', radio)
  TriggerServerEvent('pop_police:setRadio', radio)
  cb({ ok = true })
end)

RegisterNetEvent('pop_police:syncRadio', function(radio)
  SetResourceKvp('pop_police:patrolRadio', radio)
  SendNUIMessage({ action = 'syncRadio', radio = radio })
end)

RegisterNUICallback('setMatricule', function(data, cb)
  local mat = (data and data.matricule) or ''
  SetResourceKvp('pop_police:matricule', mat)
  TriggerServerEvent('pop_police:setMatricule', mat)
  cb({ ok = true })
end)

RegisterNUICallback('editAgent', function(data, cb)
  TriggerServerEvent('pop_police:editAgent', data)
  cb({ ok = true })
end)

RegisterNUICallback('startPatrol', function(data, cb)
  local cs    = (data and data.callsign) or ''
  local radio = (data and data.radio)    or ''
  SetResourceKvp('pop_police:callsign',     cs)
  SetResourceKvp('pop_police:patrolType',   data and data.type   or 'Solo')
  SetResourceKvp('pop_police:patrolSector', data and data.sector or '')
  SetResourceKvp('pop_police:patrolRadio',  radio)
  TriggerServerEvent('pop_police:setCallsign', cs)

  TriggerServerEvent('pop_police:setPatrol', {
    type     = data and data.type or 'Solo',
    callsign = cs,
    sector   = data and data.sector or '',
    radio    = radio,
    members  = data and data.members or {},
    vehNet   = data and data.vehNet or nil,
  })
  cb({ ok = true })
end)

RegisterNUICallback('endPatrol', function(_, cb)
  local oldCs = GetResourceKvpString('pop_police:callsign')

  DeleteResourceKvp('pop_police:patrolType')
  DeleteResourceKvp('pop_police:patrolSector')
  currentPatrolVehNet = nil

  if oldCs and patrolVehicleBlips[oldCs] then
    if DoesBlipExist(patrolVehicleBlips[oldCs].blip) then
      RemoveBlip(patrolVehicleBlips[oldCs].blip)
    end
    patrolVehicleBlips[oldCs] = nil
  end

  TriggerServerEvent('pop_police:endPatrol')
  cb({ ok = true })
end)

RegisterNUICallback('pingLocation', function(_, cb)
  local c = GetEntityCoords(PlayerPedId())
  TriggerServerEvent('pop_police:pingLocation', { x = c.x, y = c.y, z = c.z })
  cb({ ok = true })
end)

RegisterNUICallback('requestBackup', function(data, cb)
  local lvl = tonumber(data and data.level) or 1
  local label = data and data.label or ''
  local c = GetEntityCoords(PlayerPedId())
  TriggerServerEvent('pop_police:requestBackup', lvl, label, { x = c.x, y = c.y, z = c.z })
  cb({ ok = true })
end)

RegisterNUICallback('acceptCall', function(data, cb)
  TriggerServerEvent('pop_police:acceptBackup', data and data.id)
  cb({ ok = true })
end)

RegisterNUICallback('assignAll', function(data, cb)
  TriggerServerEvent('pop_police:assignAllToCall', data and data.id)
  cb({ ok = true })
end)

RegisterNUICallback('removeCall', function(data, cb)
  TriggerServerEvent('pop_police:removeCall', data and data.id)
  cb({ ok = true })
end)

RegisterNUICallback('clearAll', function(_, cb)
  TriggerServerEvent('pop_police:clearAllCalls')
  cb({ ok = true })
end)

RegisterNUICallback('saveBackupKey', function(data, cb)
  local key = (data and type(data.key) == 'string' and #data.key > 0) and data.key or Config.DefaultBackupKey
  SetResourceKvp('pop_police:backupKey', key)
  cb({ ok = true, key = key })
end)

-- ============================
-- RECHERCHE BDD
-- ============================
RegisterNUICallback('searchVehicleDB', function(data, cb)
  TriggerServerEvent('pop_police:searchVehicle', data and data.query or '')
  cb({ ok = true })
end)

RegisterNUICallback('searchCitizenDB', function(data, cb)
  TriggerServerEvent('pop_police:searchCitizen', data and data.query or '')
  cb({ ok = true })
end)

-- ============================
-- ASSIGNATION VEHICULE
-- ============================
RegisterNUICallback('getVehicle', function(_, cb)
  local veh = GetVehiclePedIsIn(PlayerPedId(), false)
  if veh ~= 0 then
    if not NetworkGetEntityIsNetworked(veh) then
      NetworkRegisterEntityAsNetworked(veh)
    end
    local netId = NetworkGetNetworkIdFromEntity(veh)
    local model = GetDisplayNameFromVehicleModel(GetEntityModel(veh))
    local name = GetLabelText(model)
    if name == 'NULL' then name = model end -- nom du modèle si le jeu n'a pas de libellé
    local plate = GetVehicleNumberPlateText(veh)
    cb({ netId = netId, name = name .. ' [' .. (plate or '') .. ']' })
  else
    cb({})
  end
end)

-- ============================
-- EVENTS SERVEUR -> CLIENT
-- ============================
RegisterNetEvent('pop_police:dutyState', function(state)
  onDuty = state == true
  SendNUIMessage({ action = 'duty', duty = onDuty })

  if onDuty then
    if not LocalPlayer.state.tabPoliceDuty then
      LocalPlayer.state:set('tabPoliceDuty', true, true)
    end
    -- Synchronisation immédiate pour récupérer les appels/tirs et les afficher sur la carte
    TriggerServerEvent('pop_police:requestSync')
  else
    LocalPlayer.state:set('tabPoliceDuty', false, true)
    LocalPlayer.state:set('tabPolicePos', nil, true)
    ClearAllPoliceBlips()
  end
end)

RegisterNetEvent('pop_police:units', function(units, count)
  SendNUIMessage({ action = 'units', units = units, count = count })
end)

-- Aucun identifier n'est transmis à la NUI (SPEC MDT v2, §11.2).
RegisterNetEvent('pop_police:myProfile', function(profile)
  if type(profile) ~= 'table' then return end
  if profile.matricule and profile.matricule ~= '' then
    SetResourceKvp('pop_police:matricule', profile.matricule)
  end
  SendNUIMessage({ action = 'myProfile', matricule = profile.matricule, grade = profile.grade })
end)

RegisterNetEvent('pop_police:citizenResults', function(results)
  if type(results) == 'table' then
    for _, r in pairs(results) do
      if type(r) == 'table' then r.identifier = nil end
    end
  end
  SendNUIMessage({ action = 'citizenResults', results = results })
end)

RegisterNetEvent('pop_police:vehicleResults', function(results)
  SendNUIMessage({ action = 'vehicleResults', results = results })
end)

RegisterNetEvent('pop_police:syncWanted', function(vehList, citList)
  SendNUIMessage({ action = 'syncWanted', vehicles = vehList, citizens = citList })
end)

RegisterNetEvent('pop_police:calls', function(list)
  SendNUIMessage({ action = 'calls', calls = list })
  for _, c in ipairs(list or {}) do
    if activeCalls[c.id] then
      activeCalls[c.id] = c
    end
  end
end)

RegisterNetEvent('pop_police:fullSync', function(units, list)
  SendNUIMessage({ action = 'sync', units = units, calls = list })

  -- Nettoyage des anciens blips et des anciennes zones de tirs
  for _, b in pairs(callBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
  for _, b in pairs(callRadiusBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end

  callBlips = {}
  callRadiusBlips = {}
  activeCalls = {}

  -- Création des nouveaux (createCallBlip ne fait rien hors service)
  for _, c in ipairs(list or {}) do
    activeCalls[c.id] = c
    createCallBlip(c)
  end
end)

function createCallBlip(c)
  -- [SÉCURITÉ] Hors service : aucun blip d'appel sur la carte
  if not onDuty then return end

  if not c or not c.coords then return end
  local b = AddBlipForCoord(c.coords.x + 0.0, c.coords.y + 0.0, c.coords.z + 0.0)

  -- Icône et couleur
  if c.isGunshot then
    SetBlipSprite(b, 432)
    SetBlipColour(b, 1) -- Rouge
  else
    local lvl = Config.BackupLevels[c.level] or Config.BackupLevels[1]
    SetBlipSprite(b, lvl.sprite or 161)
    SetBlipColour(b, c.level == 1 and 3 or c.level == 2 and 47 or 1)
  end

  SetBlipScale(b, 1.0)
  SetBlipAsShortRange(b, false)
  BeginTextCommandSetBlipName('STRING')

  -- Texte du blip
  if c.isGunshot then
    AddTextComponentString('Alerte : Coups de feu')
  else
    local lvl = Config.BackupLevels[c.level] or Config.BackupLevels[1]
    AddTextComponentString(('Renfort %s — %s'):format(lvl.label, c.callsign or ''))
  end
  EndTextCommandSetBlipName(b)
  PulseBlip(b)
  callBlips[c.id] = b

  if c.isGunshot then
    local rb = AddBlipForRadius(c.coords.x + 0.0, c.coords.y + 0.0, c.coords.z + 0.0, 100.0)
    SetBlipHighDetail(rb, true)
    SetBlipColour(rb, 1) -- Rouge
    SetBlipAlpha(rb, 128)
    callRadiusBlips[c.id] = rb
  end
end

RegisterNetEvent('pop_police:newBackup', function(c)
  if type(c) ~= 'table' then return end
  activeCalls[c.id] = c
  createCallBlip(c)
  if not muted then
    PlaySoundFrontend(-1, 'Beep_Red', 'DLC_HEIST_HACKING_SNAKE_SOUNDS', true)
  end
  SendNUIMessage({ action = 'newBackup', call = c })
end)

RegisterNetEvent('pop_police:callRemoved', function(id)
  activeCalls[id] = nil
  if callBlips[id] and DoesBlipExist(callBlips[id]) then
    RemoveBlip(callBlips[id])
  end
  callBlips[id] = nil

  if callRadiusBlips[id] and DoesBlipExist(callRadiusBlips[id]) then
    RemoveBlip(callRadiusBlips[id])
  end
  callRadiusBlips[id] = nil

  if routeCallId == id then
    routeCallId = nil
  end
end)

RegisterNetEvent('pop_police:backupAccepted', function(c)
  if not c or not c.coords then return end
  routeCallId = c.id
  SetNewWaypoint(c.coords.x + 0.0, c.coords.y + 0.0)
end)

RegisterNetEvent('pop_police:notifyAcceptance', function(c, accepterName)
  SendNUIMessage({ action = 'notifyAcceptance', call = c, accepterName = accepterName })
end)

RegisterNetEvent('pop_police:toast', function(text)
  -- Notification dans l'UI du F10 (même si elle est fermée)
  SendNUIMessage({ action = 'toast', text = text })
end)

RegisterNetEvent('pop_police:locationPing', function(data)
  if not data or not data.coords then return end
  local b = AddBlipForCoord(data.coords.x + 0.0, data.coords.y + 0.0, data.coords.z + 0.0)
  SetBlipSprite(b, 162); SetBlipColour(b, 5); SetBlipScale(b, 1.1)
  BeginTextCommandSetBlipName('STRING'); AddTextComponentString('Position ' .. (data.callsign or '')); EndTextCommandSetBlipName(b)
  SetBlipAsShortRange(b, false)
  SetNewWaypoint(data.coords.x + 0.0, data.coords.y + 0.0)
  SetTimeout(20000, function() if DoesBlipExist(b) then RemoveBlip(b) end end)
end)

-- ============================
-- POSITION JOUEUR + VEHICULE (seulement en service)
-- ============================
CreateThread(function()
  while true do
    if onDuty then
      local ped  = PlayerPedId()
      local c    = GetEntityCoords(ped)
      local h    = GetEntityHeading(ped)
      local kind = 'foot'
      local entNet = NetworkGetNetworkIdFromEntity(ped)

      if IsPedInAnyVehicle(ped, false) then
        local veh = GetVehiclePedIsIn(ped, false)
        c = GetEntityCoords(veh)
        h = GetEntityHeading(veh)
        kind = 'veh'
      end

      local pType = GetResourceKvpString('pop_police:patrolType')
      local pCs   = GetResourceKvpString('pop_police:callsign')
      local csName = nil
      if pType and pType ~= '' and pCs and pCs ~= '' then
        csName = pCs
      end

      local mat = GetResourceKvpString('pop_police:matricule')

      local hasRealVeh = false
      if currentPatrolVehNet then
        local pVeh = NetToVeh(currentPatrolVehNet)
        if pVeh ~= 0 and DoesEntityExist(pVeh) then
          lastPatrolVehCoords = GetEntityCoords(pVeh)
          hasRealVeh = true
        end
      else
        lastPatrolVehCoords = nil
      end

      local pVehX, pVehY, pVehZ = nil, nil, nil
      if lastPatrolVehCoords then
        pVehX, pVehY, pVehZ = lastPatrolVehCoords.x, lastPatrolVehCoords.y, lastPatrolVehCoords.z
      end

      TriggerServerEvent('pop_police:updatePos', {
        net = entNet,
        kind = kind,
        pVehNet = currentPatrolVehNet,
        x = c.x, y = c.y, z = c.z, h = h,
        pVehX = pVehX, pVehY = pVehY, pVehZ = pVehZ,
        hasRealVeh = hasRealVeh,
        cs = csName,
        mat = mat,
      })
      Wait(Config.VehicleSyncInterval)
    else
      Wait(1000)
    end
  end
end)

-- Synchronisation des positions depuis le serveur (sans OneSync)
RegisterNetEvent('pop_police:syncPositions', function(states)
  if not isPolice or not onDuty or type(states) ~= 'table' then return end
  globalOfficerStates = states
end)

-- ============================
-- GESTIONNAIRE UNIFIÉ DES BLIPS (seulement en service)
-- ============================
CreateThread(function()
  while true do
    Wait((isPolice and onDuty) and 500 or 1000) -- cadence alignée sur VehicleSyncInterval
    if isPolice and onDuty then

      -- 1. AGENTS ET PATROUILLES
      local activePatrols = {}
      local myServerId = GetPlayerServerId(PlayerId())

      for plyIdStr, pos in pairs(globalOfficerStates) do
        local plyId = tonumber(plyIdStr)
        if pos and plyId then

          -- Blip de l'agent
          if plyId ~= myServerId then
            local b = vehicleBlips[plyId]
            if not b or not DoesBlipExist(b) then
              b = AddBlipForCoord(pos.x + 0.0, pos.y + 0.0, pos.z + 0.0)
              vehicleBlips[plyId] = b
              SetBlipSprite(b, 1)
              SetBlipScale(b, 0.75)
              SetBlipCategory(b, 7)
              SetBlipColour(b, pos.cs and 38 or 3)
              SetBlipAsShortRange(b, false)
              ShowHeadingIndicatorOnBlip(b, true)
              BeginTextCommandSetBlipName('STRING')
              if pos.cs then
                if pos.mat and pos.mat ~= '' then AddTextComponentString('Unité ' .. pos.mat .. ' | ' .. pos.cs)
                else AddTextComponentString('Unité ' .. plyId .. ' | ' .. pos.cs) end
              elseif pos.mat and pos.mat ~= '' then AddTextComponentString('Unité ' .. pos.mat)
              else AddTextComponentString('Unité ' .. plyId) end
              EndTextCommandSetBlipName(b)
            else
              SetBlipCoords(b, pos.x + 0.0, pos.y + 0.0, pos.z + 0.0)
              SetBlipRotation(b, math.floor(pos.h or 0.0))
              SetBlipColour(b, pos.cs and 38 or 3)
            end
          end

          -- Données de patrouille
          if pos.cs and pos.pVehNet then
            local existing = activePatrols[pos.cs]
            -- Pas encore de données, ou ce joueur a l'entité du véhicule chargée (position plus précise)
            if not existing or (pos.hasRealVeh and not existing.hasRealVeh) then
              activePatrols[pos.cs] = {
                vehNet = pos.pVehNet,
                x = pos.pVehX or pos.x,
                y = pos.pVehY or pos.y,
                z = pos.pVehZ or pos.z,
                hasRealVeh = pos.hasRealVeh,
              }
            end
          end
        end
      end

      -- Nettoyage des blips d'agents hors service ou déconnectés
      for plyIdStr, b in pairs(vehicleBlips) do
        local plyId = tonumber(plyIdStr)
        if not globalOfficerStates[plyId] and not globalOfficerStates[tostring(plyId)] then
          if DoesBlipExist(b) then RemoveBlip(b) end
          vehicleBlips[plyIdStr] = nil
        end
      end

      -- 2. BLIPS PATROUILLES
      for cs, data in pairs(patrolVehicleBlips) do
        if not activePatrols[cs] then
          if DoesBlipExist(data.blip) then RemoveBlip(data.blip) end
          patrolVehicleBlips[cs] = nil
        end
      end

      for cs, req in pairs(activePatrols) do
        local pData = patrolVehicleBlips[cs]

        if not pData or not DoesBlipExist(pData.blip) then
          local b = AddBlipForCoord(req.x + 0.0, req.y + 0.0, req.z + 0.0)
          SetBlipSprite(b, 137)
          SetBlipColour(b, 38)
          SetBlipScale(b, 0.85)
          SetBlipAsShortRange(b, false)
          BeginTextCommandSetBlipName('STRING')
          AddTextComponentString('Patrouille ' .. tostring(cs))
          EndTextCommandSetBlipName(b)

          patrolVehicleBlips[cs] = { blip = b }
        else
          SetBlipCoords(pData.blip, req.x + 0.0, req.y + 0.0, req.z + 0.0)
        end
      end

      -- 3. SUIVI DYNAMIQUE DES APPELS DE RENFORT
      for cid, call in pairs(activeCalls) do
        if not call.isGunshot and call.requesterSrc then
          local rSrc = tonumber(call.requesterSrc)
          local pos = globalOfficerStates[rSrc] or globalOfficerStates[tostring(rSrc)]
          if pos then
            local b = callBlips[cid]
            if b and DoesBlipExist(b) then
              SetBlipCoords(b, pos.x + 0.0, pos.y + 0.0, pos.z + 0.0)
            end
          end
        end
      end

    end
  end
end)

-- Réception de l'assignation ou de la dissolution d'une patrouille par un collègue
RegisterNetEvent('pop_police:assignedToPatrol', function(patrolData)
  local oldCs = GetResourceKvpString('pop_police:callsign')

  if patrolData then
    SetResourceKvp('pop_police:callsign', patrolData.callsign)
    SetResourceKvp('pop_police:patrolType', patrolData.type)
    SetResourceKvp('pop_police:patrolSector', patrolData.sector)
    SetResourceKvp('pop_police:patrolRadio', patrolData.radio)
    currentPatrolVehNet = patrolData.vehNet
  else
    DeleteResourceKvp('pop_police:patrolType')
    DeleteResourceKvp('pop_police:patrolSector')
    currentPatrolVehNet = nil

    if oldCs and patrolVehicleBlips[oldCs] then
      if DoesBlipExist(patrolVehicleBlips[oldCs].blip) then
        RemoveBlip(patrolVehicleBlips[oldCs].blip)
      end
      patrolVehicleBlips[oldCs] = nil
    end
  end

  SendNUIMessage({
    action   = 'myProfile',
    patrol   = patrolData or false,
    callsign = patrolData and patrolData.callsign or false,
  })
end)

-- ============================
-- DÉTECTION DES COUPS DE FEU (Client)
-- ============================
local lastGunshotTime = 0

CreateThread(function()
  while true do
    local sleep = 1000
    local ped = PlayerPedId()

    -- Arme à feu en main (corps à corps exclu) : écoute des tirs
    if IsPedArmed(ped, 4) then
      sleep = 0
      if IsPedShooting(ped) and not IsPedCurrentWeaponSilenced(ped) then
        local now = GetGameTimer()
        -- Cooldown client de 15 secondes contre le spam réseau
        if now - lastGunshotTime > 15000 then
          lastGunshotTime = now
          local coords = GetEntityCoords(ped)
          TriggerServerEvent('pop_police:gunshotDetected', { x = coords.x, y = coords.y, z = coords.z })
        end
      end
    end
    Wait(sleep)
  end
end)

-- ============================
-- EXPORTS & API EXTERNE (CLIENT)
-- ============================
exports('createCall', function(level, label, coords, requesterName, callsign)
  -- Sans coordonnées : position actuelle du joueur
  if not coords then
    local pos = GetEntityCoords(PlayerPedId())
    coords = { x = pos.x, y = pos.y, z = pos.z }
  end
  -- Le serveur gère la base et l'anti-spam (et recale la position sur le ped).
  TriggerServerEvent('pop_police:server:createExternalCall', level, label, coords, requesterName, callsign)
end)

-- ============================
-- NETTOYAGE
-- ============================
AddEventHandler('onResourceStop', function(r)
  if r ~= GetCurrentResourceName() then return end
  ClearAllPoliceBlips()
  if uiOpen then
    uiOpen = false
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
  end
end)
