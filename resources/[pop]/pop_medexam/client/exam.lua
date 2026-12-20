-- pop_medexam : examen des blessures (exécuté par l'EMS).

local examining = false

local function hasEmsJob()
  if Config.DevMode then return true end
  local job = Bridge.GetJob()
  return job ~= nil and Config.EmsJobs[job.name] == true
end

local function partColor(hp)
  if hp <= 0 then return 'crit'
  elseif hp <= 35 then return 'high'
  elseif hp <= 70 then return 'med'
  else return 'low' end
end

local function stopExam()
  if not examining then return end
  examining = false
  SetNuiFocus(false, false)
  SendNUIMessage({ action = 'close' })
end

local function startExam(targetPed)
  if examining then return end
  if not DoesEntityExist(targetPed) then return end

  local targetPlayer = NetworkGetPlayerIndexFromPed(targetPed)
  if targetPlayer == -1 then
    Bridge.Notify(L('invalid_target'))
    return
  end

  local serverId = GetPlayerServerId(targetPlayer)
  local data = Player(serverId).state.medInjuries

  examining = true
  SendNUIMessage({ action = 'open' })

  CreateThread(function()
    local myPed = PlayerPedId()
    local bodyParts = Config.BodyParts
    local lastSend = 0
    while examining do
      if not DoesEntityExist(targetPed) then break end

      local dist = #(GetEntityCoords(myPed) - GetEntityCoords(targetPed))
      if dist > Config.MaxExamDistance then break end

      if IsControlJustReleased(0, Config.CloseControl) then break end

      -- Touche de fermeture lue à chaque frame, affichage envoyé toutes les ~33 ms
      local now = GetGameTimer()
      if now - lastSend < 33 then Wait(0) goto continue end
      lastSend = now

      -- Données live (relit le statebag au cas où ça change)
      data = Player(serverId).state.medInjuries or data or {}

      do
        local parts = {}
        for i = 1, #bodyParts do
          local def = bodyParts[i]
          local coords = GetPedBoneCoords(targetPed, def.boneTag, 0.0, 0.0, 0.0)
          local onScreen, sx, sy = World3dToScreen2d(coords.x, coords.y, coords.z)
          local hp = data[def.key]
          if hp == nil then hp = 100 end
          parts[#parts + 1] = {
            key      = def.key,
            label    = L('part_' .. def.key),
            hp       = hp,
            severity = partColor(hp),
            onScreen = onScreen,
            x        = sx,
            y        = sy,
          }
        end

        SendNUIMessage({ action = 'update', parts = parts })
      end
      Wait(0)
      ::continue::
    end
    stopExam()
  end)
end

-- Cible sur tous les joueurs. Le bridge n'a pas encore de ciblage « tous les joueurs » :
-- petit adaptateur local. ox_target / qb-target : option globale joueur (comme à l'origine) ;
-- sinon (touche E du bridge) : modèles freemode, limité aux autres joueurs.
local OPTIONS = {
  { name = 'pop_medexam_examine', icon = 'fas fa-heart-pulse', label = L('target_examine'),
    canInteract = function() return hasEmsJob() and not examining end,
    onSelect = function(entity) startExam(entity) end },
  { name = 'pop_medexam_treat', icon = 'fas fa-briefcase-medical', label = L('target_treat'),
    canInteract = function() return hasEmsJob() end,
    onSelect = function(entity)
      local tp = NetworkGetPlayerIndexFromPed(entity)
      if tp ~= -1 then
        TriggerServerEvent('pop_medexam:treat', GetPlayerServerId(tp))
      end
    end },
}
local promptTarget = nil

local function addTargets()
  local sys = Bridge.TargetSystem
  if sys == 'ox_target' and GetResourceState('ox_target') == 'started' then
    local opts = {}
    for i, o in ipairs(OPTIONS) do
      opts[i] = {
        name = o.name, icon = o.icon, label = o.label, distance = Config.TargetDistance,
        canInteract = o.canInteract,
        onSelect = function(data) o.onSelect(data.entity) end,
      }
    end
    exports.ox_target:addGlobalPlayer(opts)
  elseif sys == 'qb-target' and GetResourceState('qb-target') == 'started' then
    local opts = {}
    for i, o in ipairs(OPTIONS) do
      opts[i] = {
        icon = o.icon, label = o.label, canInteract = o.canInteract,
        action = function(entity) o.onSelect(entity) end,
      }
    end
    exports['qb-target']:AddGlobalPlayer({ options = opts, distance = Config.TargetDistance })
  else
    local opts = {}
    for i, o in ipairs(OPTIONS) do
      opts[i] = {
        icon = o.icon, label = o.label, distance = Config.TargetDistance,
        canInteract = function(entity)
          return entity ~= nil and entity ~= PlayerPedId() and IsPedAPlayer(entity) and o.canInteract()
        end,
        onSelect = o.onSelect,
      }
    end
    promptTarget = Bridge.Target.AddModel({ 'mp_m_freemode_01', 'mp_f_freemode_01' }, opts)
  end
end

CreateThread(addTargets)

AddEventHandler('onResourceStop', function(res)
  if res ~= GetCurrentResourceName() then return end
  stopExam()
  if GetResourceState('ox_target') == 'started' then
    pcall(function() exports.ox_target:removeGlobalPlayer({ 'pop_medexam_examine', 'pop_medexam_treat' }) end)
  end
  if GetResourceState('qb-target') == 'started' then
    pcall(function() exports['qb-target']:RemoveGlobalPlayer({ L('target_examine'), L('target_treat') }) end)
  end
  if promptTarget then Bridge.Target.Remove(promptTarget) end
end)
