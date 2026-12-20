-- POP Police : dispatch F10, côté serveur. Framework via Bridge (ESX, QBCore, Qbox, standalone).
-- Expose la table globale PopPolice (service, statut, appels) utilisée par le MDT (mdt/*.lua),
-- et relaie chaque création / fermeture d'appel vers MdtCalls s'il est chargé.

-- ============================
-- ETAT
-- ============================
-- onDuty[src] = { job, grade, callsign, situation, matricule, name, identifier, patrol, patrolId }
local onDuty = {}
local calls = {}
local globalOfficerStates = {} -- positions côté serveur (contourne le culling OneSync)
local globalAlertCounter = 0
local lastGunshotAlerts = {}
local lastExternalCalls = {}

-- Agents hors service affichés dans le F10 : jeton opaque à la place de l'identifier (jamais envoyé à la NUI).
local offTok, offId = {}, {} -- [identifier] = jeton, [jeton] = identifier

local GetPlayerPed, GetEntityCoords, TriggerClientEvent = GetPlayerPed, GetEntityCoords, TriggerClientEvent

-- Coordonnées envoyées par le client : on ne garde que x/y/z numériques
local function sanitizeCoords(c)
  if type(c) ~= 'table' and type(c) ~= 'vector3' then return nil end
  if type(c.x) ~= 'number' or type(c.y) ~= 'number' or type(c.z) ~= 'number' then return nil end
  return { x = c.x, y = c.y, z = c.z }
end

-- Le joueur est-il à moins de maxDist de ces coordonnées ? (OneSync)
local function isNear(src, c, maxDist)
  local ped = GetPlayerPed(src)
  if not ped or ped == 0 then return true end
  local pc = GetEntityCoords(ped)
  if pc.x == 0.0 and pc.y == 0.0 then return true end
  return #(pc - vector3(c.x, c.y, c.z)) <= maxDist
end

-- Position serveur du ped ({ x, y, z }) ou nil.
local function pedCoords(src)
  local ped = GetPlayerPed(src)
  if not ped or ped == 0 then return nil end
  local pc = GetEntityCoords(ped)
  if pc.x == 0.0 and pc.y == 0.0 then return nil end
  return { x = pc.x, y = pc.y, z = pc.z }
end

local function str(v, max)
  if v == nil then return '' end
  return tostring(v):sub(1, max)
end

local function clampLevel(level)
  level = math.floor(tonumber(level) or 1)
  if level < 1 then level = 1 elseif level > 3 then level = 3 end
  return level
end

-- « Prénom Nom » → prénom, nom (colonnes de tab_police_officers).
local function splitName(full)
  full = tostring(full or '')
  local f, l = full:match('^(%S+)%s+(.+)$')
  return f or full, l or ''
end

local function offToken(identifier)
  local t = offTok[identifier]
  if t then return t end
  repeat t = ('o%x%x'):format(math.random(0, 0xffffff), math.random(0, 0xffffff)) until not offId[t]
  offTok[identifier], offId[t] = t, identifier
  return t
end

-- wantedVehicles[id] = { id, plate, model, note }
local wantedVehicles = {}
-- wantedCitizens[id] = { id, name, reason, desc }
local wantedCitizens = {}

-- Relais vers le MDT (chargé après ce fichier : présence testée à chaque appel).
local function mdt(fnName, ...)
  if not MdtCalls or type(MdtCalls[fnName]) ~= 'function' then return nil end
  local ok, res = pcall(MdtCalls[fnName], ...)
  if not ok then print(('[pop_police] MdtCalls.%s: %s'):format(fnName, tostring(res))) return nil end
  return res
end

-- Création des tables SQL, nettoyage des patrouilles et chargement des données au démarrage
MySQL.ready(function()
  local queries = {
    [[
      CREATE TABLE IF NOT EXISTS `tab_police_officers` (
        `identifier` varchar(64) NOT NULL,
        `job` varchar(32) NOT NULL,
        `firstname` varchar(64) DEFAULT NULL,
        `lastname` varchar(64) DEFAULT NULL,
        `grade` varchar(32) DEFAULT NULL,
        `matricule` varchar(8) DEFAULT '',
        `on_duty` tinyint(1) DEFAULT 0,
        PRIMARY KEY (`identifier`,`job`)
      );
    ]],
    [[
      CREATE TABLE IF NOT EXISTS `tab_police_patrols` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `job` varchar(32) NOT NULL,
        `callsign` varchar(32) DEFAULT NULL,
        `type` varchar(16) DEFAULT NULL,
        `sector` varchar(64) DEFAULT NULL,
        `radio` varchar(16) DEFAULT NULL,
        `leader_identifier` varchar(64) DEFAULT NULL,
        PRIMARY KEY (`id`)
      );
    ]],
    [[
      CREATE TABLE IF NOT EXISTS `tab_police_patrol_members` (
        `patrol_id` int(11) NOT NULL,
        `identifier` varchar(64) NOT NULL,
        UNIQUE KEY `unique_member` (`patrol_id`,`identifier`)
      );
    ]],
    [[
      CREATE TABLE IF NOT EXISTS `tab_wanted_vehicles` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `plate` varchar(16) DEFAULT NULL,
        `model` varchar(64) DEFAULT NULL,
        `note` text DEFAULT NULL,
        PRIMARY KEY (`id`)
      );
    ]],
    [[
      CREATE TABLE IF NOT EXISTS `tab_wanted_citizens` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `name` varchar(64) DEFAULT NULL,
        `reason` varchar(255) DEFAULT NULL,
        `desc` text DEFAULT NULL,
        PRIMARY KEY (`id`)
      );
    ]],
    [[
      CREATE TABLE IF NOT EXISTS `tab_police_calls` (
        `id` int(11) NOT NULL AUTO_INCREMENT,
        `level` int(11) DEFAULT 1,
        `label` varchar(64) DEFAULT NULL,
        `requesterName` varchar(64) DEFAULT NULL,
        `callsign` varchar(32) DEFAULT NULL,
        `patrol` longtext DEFAULT NULL,
        `coords` longtext DEFAULT NULL,
        `accepted` longtext DEFAULT NULL,
        `createdAt` bigint(20) DEFAULT NULL,
        `isGunshot` tinyint(1) DEFAULT 0,
        `allAssigned` tinyint(1) DEFAULT 0,
        PRIMARY KEY (`id`)
      );
    ]]
  }

  for _, query in ipairs(queries) do
    MySQL.query.await(query)
  end
  if Config.Debug then print('^2[pop_police] SQL tables checked.^0') end

  MySQL.query.await('DELETE FROM tab_police_patrols')
  MySQL.query.await('DELETE FROM tab_police_patrol_members')

  -- Avis de recherche
  local vRows = MySQL.query.await('SELECT * FROM tab_wanted_vehicles')
  if vRows then
    for _, r in ipairs(vRows) do
      wantedVehicles[tostring(r.id)] = { id = r.id, plate = r.plate, model = r.model, note = r.note }
    end
  end

  local cRows = MySQL.query.await('SELECT * FROM tab_wanted_citizens')
  if cRows then
    for _, r in ipairs(cRows) do
      wantedCitizens[tostring(r.id)] = { id = r.id, name = r.name, reason = r.reason, desc = r.desc }
    end
  end

  -- Renforts effacés au redémarrage (on garde les tirs)
  MySQL.query.await('DELETE FROM tab_police_calls WHERE isGunshot = 0 OR isGunshot = false')

  -- Alertes persistantes
  local callRows = MySQL.query.await('SELECT * FROM tab_police_calls ORDER BY id ASC')
  if callRows then
    globalAlertCounter = 0
    for _, r in ipairs(callRows) do
      globalAlertCounter = globalAlertCounter + 1
      calls[r.id] = {
        id            = r.id,
        level         = r.level,
        label         = r.label,
        requesterName = r.requesterName,
        callsign      = r.callsign,
        patrol        = r.patrol and json.decode(r.patrol) or nil,
        coords        = r.coords and json.decode(r.coords) or nil,
        accepted      = r.accepted and json.decode(r.accepted) or {},
        createdAt     = r.createdAt,
        isGunshot     = r.isGunshot == 1 or r.isGunshot == true,
        allAssigned   = r.allAssigned == 1 or r.allAssigned == true,
        alertNum      = globalAlertCounter
      }
    end
    if Config.Debug then print(('^2[pop_police] %d pending alerts loaded.^0'):format(#callRows)) end
  end
end)

local function isPoliceJob(job)
  if not job then return false end
  for _, j in ipairs(Config.PoliceJobs) do
    if job == j then return true end
  end
  return false
end

local function isPlayerAllowed(src)
  if not src or not Bridge.GetPlayer(src) then return false end
  if Config.DevMode then return true end
  if Bridge.IsAdmin(src) then return true end
  local job = Bridge.GetJob(src)
  return isPoliceJob(job and job.name)
end

local function getPoliceSources()
  local list = {}
  for src, _ in pairs(onDuty) do
    list[#list + 1] = src
  end
  return list
end

local function getAllUnits(targetJob, cb)
  local query = 'SELECT identifier, job, firstname, lastname, grade, matricule FROM tab_police_officers WHERE job = ?'
  local args = { targetJob }

  if Config.DevMode then
    query = 'SELECT identifier, job, firstname, lastname, grade, matricule FROM tab_police_officers'
    args = {}
  end

  MySQL.query(query, args, function(dbOfficers)
    local units = {}
    local usedIdentifiers = {}

    -- 1. Agents en service
    for src, d in pairs(onDuty) do
      if Config.DevMode or d.job == targetJob then
        if d.identifier then usedIdentifiers[d.identifier] = true end
        units[#units + 1] = {
          src       = src,
          id        = src,
          name      = d.name,
          grade     = d.grade,
          callsign  = d.callsign,
          situation = d.situation,
          patrol    = d.patrol,
          matricule = d.matricule or '',
          duty      = true,
        }
      end
    end

    -- 2. Agents hors service (base) : jeton opaque à la place de l'identifier
    if dbOfficers then
      for _, row in ipairs(dbOfficers) do
        if not usedIdentifiers[row.identifier] then
          local tok = offToken(row.identifier)
          units[#units + 1] = {
            src       = tok,
            id        = tok,
            name      = (row.firstname or '') .. ' ' .. (row.lastname or ''),
            grade     = row.grade or '',
            callsign  = '',
            situation = '',
            patrol    = nil,
            matricule = row.matricule or '',
            duty      = false,
          }
          usedIdentifiers[row.identifier] = true
        end
      end
    end

    cb(units)
  end)
end

local function broadcastUnits(targetJob)
  getAllUnits(targetJob, function(units)
    for src, d in pairs(onDuty) do
      if Config.DevMode or d.job == targetJob then
        TriggerClientEvent('pop_police:units', src, units, #units)
      end
    end
  end)
  if Mdt and Mdt.Push then Mdt.Push('units', {}) end
end

local function broadcastCalls()
  local list = {}
  for _, c in pairs(calls) do
    list[#list + 1] = c
  end
  for _, src in ipairs(getPoliceSources()) do
    TriggerClientEvent('pop_police:calls', src, list)
  end
end

local function autoRemoveCalls(src, pId)
  local changed = false
  for cid, c in pairs(calls) do
    if (src and c.requesterSrc == src) or (pId and c.patrol and c.patrol.id == pId) then
      calls[cid] = nil
      MySQL.query('DELETE FROM tab_police_calls WHERE id = ?', { cid })
      for _, dst in ipairs(getPoliceSources()) do
        TriggerClientEvent('pop_police:callRemoved', dst, cid)
      end
      mdt('CloseFromF10', cid, nil) -- fermeture système
      changed = true
    end
  end
  if changed then broadcastCalls() end
end

-- ============================
-- SYNCHRONISATION DES POSITIONS (Bypass OneSync)
-- ============================
RegisterNetEvent('pop_police:updatePos', function(pos)
  local src = source
  if not onDuty[src] or type(pos) ~= 'table' then return end
  if type(pos.x) ~= 'number' or type(pos.y) ~= 'number' or type(pos.z) ~= 'number' then return end
  local function num(v) return type(v) == 'number' and v or nil end
  globalOfficerStates[src] = {
    net = num(pos.net), kind = pos.kind == 'veh' and 'veh' or 'foot',
    pVehNet = num(pos.pVehNet),
    x = pos.x, y = pos.y, z = pos.z, h = num(pos.h),
    pVehX = num(pos.pVehX), pVehY = num(pos.pVehY), pVehZ = num(pos.pVehZ),
    hasRealVeh = pos.hasRealVeh == true,
    cs = type(pos.cs) == 'string' and pos.cs:sub(1, 32) or nil,
    mat = type(pos.mat) == 'string' and pos.mat:sub(1, 8) or nil,
  }
end)

-- Diffusion des positions : la boucle ne tourne que s'il y a des agents en service.
CreateThread(function()
  while true do
    if next(onDuty) == nil then
      Wait(2000)
    else
      Wait(500)
      for _, src in ipairs(getPoliceSources()) do
        TriggerClientEvent('pop_police:syncPositions', src, globalOfficerStates)
      end
    end
  end
end)

-- ============================
-- PRISE DE SERVICE
-- ============================

-- Fin de service : patrouille, appels, état. notifyClient = false quand le joueur est parti.
local function endDuty(src, notifyClient)
  local d = onDuty[src]
  if not d then return false end
  local job, pId, ident = d.job, d.patrolId, d.identifier
  autoRemoveCalls(src, pId)
  if pId then
    MySQL.query('DELETE FROM tab_police_patrols WHERE id = ?', { pId })
  end
  onDuty[src] = nil
  globalOfficerStates[src] = nil
  if ident then
    MySQL.query('UPDATE tab_police_officers SET on_duty=0 WHERE identifier=? AND job=?', { ident, job })
  end
  if notifyClient ~= false then TriggerClientEvent('pop_police:dutyState', src, false) end
  if Mdt and Mdt.OnDutyChange then pcall(Mdt.OnDutyChange, src, false) end
  broadcastUnits(job)
  return true
end

-- Même logique que l'event pop_police:setDuty. À appeler dans un thread (requête attendue).
-- Renvoie l'état de service final.
local function setDuty(src, state)
  if not isPlayerAllowed(src) then return onDuty[src] ~= nil end
  if not state then
    endDuty(src, true)
    return false
  end
  if onDuty[src] then
    -- NOTE: déjà en service : on ne réinitialise ni la patrouille ni le statut.
    TriggerClientEvent('pop_police:dutyState', src, true)
    return true
  end

  local jobData = Bridge.GetJob(src) or {}
  local job   = jobData.name or ''
  local ident = Bridge.GetIdentifier(src)
  if not ident then return false end
  local fullName = Bridge.GetName(src) or GetPlayerName(src) or ''
  local firstName, lastName = splitName(fullName)
  local grade = isPoliceJob(job) and (jobData.gradeLabel or '') or (Config.DevMode and Config.DevGrade) or ''

  -- Matricule sauvegardé (peu importe le job pour éviter les pertes)
  local rows = MySQL.query.await('SELECT matricule FROM tab_police_officers WHERE identifier = ? AND matricule != "" LIMIT 1', { ident })
  if not GetPlayerName(src) then return false end -- parti pendant la requête
  local mat = (rows and rows[1] and rows[1].matricule) or ''
  onDuty[src] = {
    job        = job,
    grade      = grade,
    callsign   = '#' .. src,
    situation  = '10-8',
    matricule  = mat,
    name       = fullName,
    identifier = ident,
  }
  MySQL.query(
    'INSERT INTO tab_police_officers (identifier, job, firstname, lastname, grade, on_duty) VALUES (?,?,?,?,?,1) '
    .. 'ON DUPLICATE KEY UPDATE firstname=VALUES(firstname), lastname=VALUES(lastname), grade=VALUES(grade), on_duty=1',
    { ident, job, firstName, lastName, grade }
  )
  local vList = {}
  for _, v in pairs(wantedVehicles) do vList[#vList + 1] = v end
  local cList = {}
  for _, c in pairs(wantedCitizens) do cList[#cList + 1] = c end
  TriggerClientEvent('pop_police:syncWanted', src, vList, cList)
  TriggerClientEvent('pop_police:dutyState', src, true)
  TriggerClientEvent('pop_police:myProfile', src, { matricule = mat, grade = grade })
  if Mdt and Mdt.OnDutyChange then pcall(Mdt.OnDutyChange, src, true) end
  broadcastUnits(job)
  return true
end

RegisterNetEvent('pop_police:setDuty', function(state)
  setDuty(source, state == true)
end)

RegisterNetEvent('pop_police:setRadio', function(radio)
  local src = source
  if not onDuty[src] then return end
  local pId = onDuty[src].patrolId
  local newRadio = tostring(radio or ''):sub(1, 16)

  if pId then
    MySQL.query('UPDATE tab_police_patrols SET radio=? WHERE id=?', { newRadio, pId })
    for s, d in pairs(onDuty) do
      if d.patrolId == pId then
        if onDuty[s].patrol then onDuty[s].patrol.radio = newRadio end
        TriggerClientEvent('pop_police:syncRadio', s, newRadio)
      end
    end
    broadcastUnits(onDuty[src].job)
  end
end)

-- Même logique que l'event pop_police:setSituation (s'applique à toute la patrouille).
local function setSituation(src, code)
  if not onDuty[src] then return false end
  local newSit = tostring(code or ''):sub(1, 16)

  local pId = onDuty[src].patrolId
  if pId then
    for s, d in pairs(onDuty) do
      if d.patrolId == pId then
        onDuty[s].situation = newSit
        TriggerClientEvent('pop_police:syncSituation', s, newSit)
      end
    end
  else
    onDuty[src].situation = newSit
    -- NOTE: l'agent seul reçoit aussi la synchro, pour que son F10 suive un changement fait depuis le MDT.
    TriggerClientEvent('pop_police:syncSituation', src, newSit)
  end

  broadcastUnits(onDuty[src].job)
  return true
end

RegisterNetEvent('pop_police:setSituation', function(code)
  setSituation(source, code)
end)

RegisterNetEvent('pop_police:setCallsign', function(cs)
  local src = source
  if not onDuty[src] then return end
  onDuty[src].callsign = tostring(cs or ''):sub(1, 12)
  broadcastUnits(onDuty[src].job)
end)

RegisterNetEvent('pop_police:setMatricule', function(mat)
  local src = source
  if not isPlayerAllowed(src) then return end
  local ident = Bridge.GetIdentifier(src)
  if not ident then return end

  mat = tostring(mat or ''):sub(1, 8)
  if onDuty[src] then
    onDuty[src].matricule = mat
  end

  local jobData   = Bridge.GetJob(src) or {}
  local job       = onDuty[src] and onDuty[src].job or jobData.name or ''
  local firstName, lastName = splitName(Bridge.GetName(src))
  local grade     = onDuty[src] and onDuty[src].grade or jobData.gradeLabel or ''

  MySQL.query(
    'INSERT INTO tab_police_officers (identifier, job, firstname, lastname, grade, matricule, on_duty) VALUES (?,?,?,?,?,?,?) '
    .. 'ON DUPLICATE KEY UPDATE firstname=VALUES(firstname), lastname=VALUES(lastname), grade=VALUES(grade), matricule=VALUES(matricule)',
    { ident, job, firstName, lastName, grade, mat, onDuty[src] and 1 or 0 }
  )

  if onDuty[src] then
    broadcastUnits(onDuty[src].job)
  end
end)

RegisterNetEvent('pop_police:setPatrol', function(data)
  local src = source
  if not isPlayerAllowed(src) or type(data) ~= 'table' then return end
  if not onDuty[src] then return end

  local job   = onDuty[src].job
  local ident = onDuty[src].identifier
  local cs    = tostring(data.callsign or ''):sub(1, 32)
  local ptype = tostring(data.type     or 'Solo'):sub(1, 16)
  local sector= tostring(data.sector   or ''):sub(1, 64)
  local radio = tostring(data.radio    or ''):sub(1, 16)
  local vehNet = data.vehNet and tonumber(data.vehNet) or nil
  local members = type(data.members) == 'table' and data.members or {}

  -- Cohérence du nombre de membres selon le type
  local expectedMembers = 0
  if ptype == 'Adam' or ptype == 'Henry-01' then expectedMembers = 1
  elseif ptype == 'William' then expectedMembers = 3
  elseif ptype == 'David' then expectedMembers = 4
  end

  if #members < expectedMembers then
    TriggerClientEvent('pop_police:toast', src, L('f10_patrol_members'))
    return
  end

  if onDuty[src].patrolId then
    MySQL.query('DELETE FROM tab_police_patrols WHERE id=?', { onDuty[src].patrolId })
  end

  MySQL.insert(
    'INSERT INTO tab_police_patrols (job, callsign, type, sector, radio, leader_identifier) VALUES (?,?,?,?,?,?)',
    { job, cs, ptype, sector, radio, ident },
    function(id)
      if not id or id == 0 or not onDuty[src] then return end

      MySQL.query('INSERT IGNORE INTO tab_police_patrol_members (patrol_id, identifier) VALUES (?,?)', { id, ident })

      onDuty[src].patrol = { type = ptype, callsign = cs, sector = sector, radio = radio, id = id, vehNet = vehNet }
      onDuty[src].patrolId = id
      onDuty[src].callsign = cs
      TriggerClientEvent('pop_police:assignedToPatrol', src, onDuty[src].patrol)

      -- Membres sélectionnés (s'ils sont en service)
      for _, memSrcStr in ipairs(members) do
        local memSrc = tonumber(memSrcStr)
        if memSrc and onDuty[memSrc] and onDuty[memSrc].identifier then
          MySQL.query('INSERT IGNORE INTO tab_police_patrol_members (patrol_id, identifier) VALUES (?,?)', { id, onDuty[memSrc].identifier })
          onDuty[memSrc].patrol = { type = ptype, callsign = cs, sector = sector, radio = radio, id = id, vehNet = vehNet }
          onDuty[memSrc].patrolId = id
          onDuty[memSrc].callsign = cs
          TriggerClientEvent('pop_police:assignedToPatrol', memSrc, onDuty[memSrc].patrol)
          TriggerClientEvent('pop_police:toast', memSrc, L('f10_patrol_assigned', cs, onDuty[src].callsign))
        end
      end

      broadcastUnits(job)
    end
  )
end)

RegisterNetEvent('pop_police:editAgent', function(data)
  local src = source
  if not isPlayerAllowed(src) then return end
  if not onDuty[src] then return end

  if type(data) ~= 'table' then return end
  local targetSrc = data.targetSrc
  local grade = tostring(data.grade or ''):sub(1, 32)
  local validGrade = false
  for _, g in ipairs(Config.Grades or {}) do
    if g == grade then validGrade = true break end
  end
  if not validGrade then return end
  local mat = tostring(data.matricule or ''):sub(1, 8)
  local targetSrcNum = tonumber(targetSrc)

  if targetSrcNum and targetSrcNum == src then
    onDuty[src].grade = grade
    onDuty[src].matricule = mat
    MySQL.query('UPDATE tab_police_officers SET grade=?, matricule=? WHERE identifier=?', { grade, mat, onDuty[src].identifier })
    broadcastUnits(onDuty[src].job)
  elseif targetSrcNum and onDuty[targetSrcNum] then
    onDuty[targetSrcNum].grade = grade
    onDuty[targetSrcNum].matricule = mat
    if onDuty[targetSrcNum].identifier then
      MySQL.query('UPDATE tab_police_officers SET grade=?, matricule=? WHERE identifier=?', { grade, mat, onDuty[targetSrcNum].identifier })
    end
    broadcastUnits(onDuty[targetSrcNum].job)
  else
    -- Agent hors service : jeton opaque reçu de la NUI, résolu ici.
    local ident = type(targetSrc) == 'string' and offId[targetSrc]
    if not ident then return end
    if Config.DevMode then
      MySQL.query('UPDATE tab_police_officers SET grade=?, matricule=? WHERE identifier=?', { grade, mat, ident })
    else
      MySQL.query('UPDATE tab_police_officers SET grade=?, matricule=? WHERE identifier=? AND job=?', { grade, mat, ident, onDuty[src].job })
    end
    broadcastUnits(onDuty[src].job)
  end
end)

RegisterNetEvent('pop_police:endPatrol', function()
  local src = source
  if not onDuty[src] or not onDuty[src].patrolId then return end

  local pId = onDuty[src].patrolId
  autoRemoveCalls(nil, pId)
  MySQL.query('DELETE FROM tab_police_patrols WHERE id=?', { pId })

  for s, d in pairs(onDuty) do
    if d.patrolId == pId then
      onDuty[s].patrol = nil
      onDuty[s].patrolId = nil
      TriggerClientEvent('pop_police:assignedToPatrol', s, nil)
      if s ~= src then
        TriggerClientEvent('pop_police:toast', s, L('f10_patrol_dissolved'))
      end
    end
  end
  broadcastUnits(onDuty[src].job)
end)

-- ============================
-- DEMANDE DE RENFORT
-- ============================
RegisterNetEvent('pop_police:requestBackup', function(level, label, coords)
  local src = source
  if not isPlayerAllowed(src) or not onDuty[src] then return end

  -- Anti-spam : une demande active par agent / patrouille
  local myPatrolId = onDuty[src].patrol and onDuty[src].patrol.id or nil
  for _, c in pairs(calls) do
    if not c.isGunshot then
      if c.requesterSrc == src then
        TriggerClientEvent('pop_police:toast', src, L('f10_backup_active'))
        return
      elseif myPatrolId and c.patrol and c.patrol.id == myPatrolId then
        TriggerClientEvent('pop_police:toast', src, L('f10_backup_patrol_active'))
        return
      end
    end
  end

  coords = sanitizeCoords(coords)
  if not coords or not isNear(src, coords, 50.0) then return end

  level = clampLevel(level)
  label = tostring(label or ''):sub(1, 64)

  local reqName = onDuty[src].name or ''
  local cSign = onDuty[src].callsign
  local pData = onDuty[src].patrol
  local now = os.time()

  local actualJob = onDuty[src].job
  local jobName = (Config.DevMode and Config.DevJob) or actualJob
  local deptName = Config.DeptNames[jobName] or Config.DeptNames.default or 'LSPD'

  globalAlertCounter = globalAlertCounter + 1
  local alertNum = globalAlertCounter

  MySQL.insert('INSERT INTO tab_police_calls (level, label, requesterName, callsign, patrol, coords, accepted, createdAt, isGunshot) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)', {
    level, label, reqName, cSign,
    pData and json.encode(pData) or nil,
    json.encode(coords), json.encode({}), now, 0
  }, function(id)
    if id and id > 0 then
      local call = {
        id            = id,
        level         = level,
        label         = label,
        requesterSrc  = src,
        requesterName = reqName,
        callsign      = cSign,
        patrol        = pData,
        coords        = coords,
        accepted      = {},
        createdAt     = now,
        isGunshot     = false,
        dept          = deptName,
        alertNum      = alertNum
      }
      calls[id] = call

      for _, dst in ipairs(getPoliceSources()) do
        TriggerClientEvent('pop_police:newBackup', dst, call)
      end
      broadcastCalls()
      mdt('FromF10', call, { source = 'backup', code = '10-78', titleKey = 'mdt_call_backup', title = label ~= '' and label or nil, creatorSrc = src })
    end
  end)
end)

RegisterNetEvent('pop_police:acceptBackup', function(callId)
  local src = source
  local c = calls[callId]
  if not c or not onDuty[src] then return end

  if not onDuty[src].patrol then
    TriggerClientEvent('pop_police:toast', src, L('f10_no_patrol'))
    return
  end

  c.accepted[tostring(src)] = onDuty[src].patrol.callsign or onDuty[src].callsign or L('f10_unit')
  MySQL.query('UPDATE tab_police_calls SET accepted = ? WHERE id = ?', { json.encode(c.accepted), callId })

  TriggerClientEvent('pop_police:backupAccepted', src, c)

  local accepterName = c.accepted[tostring(src)]
  for _, dst in ipairs(getPoliceSources()) do
    TriggerClientEvent('pop_police:notifyAcceptance', dst, c, accepterName)
  end

  broadcastCalls()
end)

RegisterNetEvent('pop_police:assignAllToCall', function(callId)
  local src = source
  local c = calls[callId]
  if not c or not onDuty[src] then return end

  c.allAssigned = true
  for _, dst in ipairs(getPoliceSources()) do
    c.accepted[tostring(dst)] = true
    TriggerClientEvent('pop_police:backupAccepted', dst, c)
  end

  MySQL.query('UPDATE tab_police_calls SET allAssigned = 1, accepted = ? WHERE id = ?', { json.encode(c.accepted), callId })
  broadcastCalls()
end)

-- Retire un appel du F10 sans prévenir le MDT (utilisé quand la fermeture vient du MDT).
local function removeCall(callId)
  if not calls[callId] then return false end
  calls[callId] = nil
  MySQL.query('DELETE FROM tab_police_calls WHERE id = ?', { callId })
  for _, dst in ipairs(getPoliceSources()) do
    TriggerClientEvent('pop_police:callRemoved', dst, callId)
  end
  broadcastCalls()
  return true
end

RegisterNetEvent('pop_police:removeCall', function(callId)
  local src = source
  if not onDuty[src] then return end
  if removeCall(callId) then mdt('CloseFromF10', callId, src) end
end)

RegisterNetEvent('pop_police:clearAllCalls', function()
  local src = source
  if not onDuty[src] then return end
  local ids = {}
  for cid in pairs(calls) do
    ids[#ids + 1] = cid
    for _, dst in ipairs(getPoliceSources()) do
      TriggerClientEvent('pop_police:callRemoved', dst, cid)
    end
  end
  calls = {}

  MySQL.query('DELETE FROM tab_police_calls', {})
  broadcastCalls()
  for _, cid in ipairs(ids) do mdt('CloseFromF10', cid, src) end
end)

-- Synchro initiale quand l'UI demande l'état complet (à l'ouverture de la tablette)
RegisterNetEvent('pop_police:requestSync', function()
  local src = source
  if not isPlayerAllowed(src) then return end

  local jobData = Bridge.GetJob(src) or {}
  local ident = Bridge.GetIdentifier(src)

  getAllUnits(jobData.name, function(units)
    local list = {}
    for _, c in pairs(calls) do list[#list + 1] = c end
    TriggerClientEvent('pop_police:fullSync', src, units, list)

    local vList = {}
    for _, v in pairs(wantedVehicles) do vList[#vList + 1] = v end
    local cList = {}
    for _, c in pairs(wantedCitizens) do cList[#cList + 1] = c end
    TriggerClientEvent('pop_police:syncWanted', src, vList, cList)

    -- Profil de l'agent (sans identifier : il n'est jamais envoyé à la NUI)
    MySQL.query('SELECT matricule, grade FROM tab_police_officers WHERE identifier = ? AND matricule != "" LIMIT 1', { ident or '' }, function(rows)
      local mat = ''
      local grade = jobData.gradeLabel or ''

      if Config.DevMode and not isPoliceJob(jobData.name) then
        grade = Config.DevGrade
      end

      if rows and rows[1] then
        mat = rows[1].matricule or ''
        if rows[1].grade and rows[1].grade ~= '' then
          grade = rows[1].grade
        end
      end

      TriggerClientEvent('pop_police:myProfile', src, { matricule = mat, grade = grade })
    end)
  end)
end)

RegisterNetEvent('pop_police:pingLocation', function(coords)
  local src = source
  coords = sanitizeCoords(coords)
  if not onDuty[src] or not coords then return end
  local cs = onDuty[src].callsign or ('#' .. src)
  for _, dst in ipairs(getPoliceSources()) do
    TriggerClientEvent('pop_police:locationPing', dst, { callsign = cs, coords = coords })
  end
end)

AddEventHandler('playerDropped', function()
  local src = source
  endDuty(src, false)
  lastGunshotAlerts[src] = nil
  lastExternalCalls[src] = nil
end)

-- Retour au choix du personnage : même nettoyage qu'un départ.
Bridge.OnPlayerUnloaded(function(src)
  endDuty(src, true)
end)

-- Changement de métier : fin de service si le joueur n'est plus autorisé.
Bridge.OnJobChange(function(src)
  if onDuty[src] and not isPlayerAllowed(src) then
    endDuty(src, true)
  end
  if Mdt and Mdt.OnJobChange then pcall(Mdt.OnJobChange, src) end
end)

-- ============================
-- RECHERCHE VÉHICULE
-- ============================
RegisterNetEvent('pop_police:searchVehicle', function(query)
  local src = source
  if not isPlayerAllowed(src) then return end
  if not onDuty[src] then return end

  query = tostring(query or ''):match('^%s*(.-)%s*$') or ''
  if #query < 2 then
    TriggerClientEvent('pop_police:vehicleResults', src, {})
    return
  end
  query = query:sub(1, 32)

  local results = {}
  for _, row in ipairs(Db.SearchPlates(query, 10)) do
    results[#results + 1] = { plate = row.plate, model = row.model or L('f10_unknown_model') }
  end
  TriggerClientEvent('pop_police:vehicleResults', src, results)
end)

-- ============================
-- RECHERCHE CITOYEN
-- ============================
RegisterNetEvent('pop_police:searchCitizen', function(query)
  local src = source
  if not isPlayerAllowed(src) then return end
  if not onDuty[src] then return end

  query = tostring(query or ''):match('^%s*(.-)%s*$') or ''
  if #query < 2 then
    TriggerClientEvent('pop_police:citizenResults', src, {})
    return
  end
  query = query:sub(1, 64)

  -- Correctif : l'identifier n'est plus envoyé à la NUI (il était affiché en clair).
  local results = {}
  for _, row in ipairs(Db.SearchCitizens(query, 10)) do
    results[#results + 1] = { name = row.name, dob = row.dob or '' }
  end
  TriggerClientEvent('pop_police:citizenResults', src, results)
end)

-- ============================
-- AVIS DE RECHERCHE PERSISTANTS
-- ============================
local function broadcastWanted()
  local vList = {}
  for _, v in pairs(wantedVehicles) do vList[#vList + 1] = v end
  local cList = {}
  for _, c in pairs(wantedCitizens) do cList[#cList + 1] = c end

  for _, src in ipairs(Bridge.GetPlayers()) do
    if isPlayerAllowed(src) then
      TriggerClientEvent('pop_police:syncWanted', src, vList, cList)
    end
  end
end

RegisterNetEvent('pop_police:addWantedVehicle', function(data)
  local src = source
  if not isPlayerAllowed(src) or type(data) ~= 'table' then return end
  local plate, model, note = str(data.plate, 16), str(data.model, 64), str(data.note, 1000)

  MySQL.insert('INSERT INTO tab_wanted_vehicles (plate, model, note) VALUES (?, ?, ?)', {
    plate, model, note
  }, function(id)
    if id and id > 0 then
      wantedVehicles[tostring(id)] = { id = id, plate = plate, model = model, note = note }
      broadcastWanted()
    else
      TriggerClientEvent('pop_police:toast', src, L('f10_db_error'))
    end
  end)
end)

RegisterNetEvent('pop_police:removeWantedVehicle', function(id)
  local src = source
  if not isPlayerAllowed(src) or not id then return end
  id = tonumber(id)
  if not id then return end

  MySQL.query('DELETE FROM tab_wanted_vehicles WHERE id = ?', { id }, function()
    wantedVehicles[tostring(id)] = nil
    broadcastWanted()
  end)
end)

RegisterNetEvent('pop_police:addWantedCitizen', function(data)
  local src = source
  if not isPlayerAllowed(src) or type(data) ~= 'table' then return end
  local name, reason, desc = str(data.name, 64), str(data.reason, 255), str(data.desc, 1000)

  MySQL.insert('INSERT INTO tab_wanted_citizens (name, reason, `desc`) VALUES (?, ?, ?)', {
    name, reason, desc
  }, function(id)
    if id and id > 0 then
      wantedCitizens[tostring(id)] = { id = id, name = name, reason = reason, desc = desc }
      broadcastWanted()
    else
      TriggerClientEvent('pop_police:toast', src, L('f10_db_error'))
    end
  end)
end)

RegisterNetEvent('pop_police:removeWantedCitizen', function(id)
  local src = source
  if not isPlayerAllowed(src) or not id then return end
  id = tonumber(id)
  if not id then return end

  MySQL.query('DELETE FROM tab_wanted_citizens WHERE id = ?', { id }, function()
    wantedCitizens[tostring(id)] = nil
    broadcastWanted()
  end)
end)

-- ============================
-- GESTION DES COUPS DE FEU (Serveur)
-- ============================

RegisterNetEvent('pop_police:gunshotDetected', function(coords)
  local src = source
  coords = sanitizeCoords(coords)
  if not coords or not isNear(src, coords, 50.0) then return end

  local now = os.time()
  if lastGunshotAlerts[src] and (now - lastGunshotAlerts[src]) < 10 then return end
  lastGunshotAlerts[src] = now

  -- Une seule alerte par zone (85 m)
  local cv = vector3(coords.x, coords.y, coords.z)
  for _, call in pairs(calls) do
    if call.isGunshot and call.coords then
      if #(cv - vector3(call.coords.x + 0.0, call.coords.y + 0.0, call.coords.z + 0.0)) <= 85.0 then return end
    end
  end

  globalAlertCounter = globalAlertCounter + 1
  local alertNum = globalAlertCounter
  local label, requester = L('f10_gunshot_label'), L('f10_gunshot_requester')
  local dept = Config.DeptNames.default or 'LSPD'

  MySQL.insert('INSERT INTO tab_police_calls (level, label, requesterName, callsign, coords, accepted, createdAt, isGunshot) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', {
    3, label, requester, dept,
    json.encode(coords), json.encode({}), now, 1
  }, function(id)
    if id and id > 0 then
      local call = {
        id            = id,
        level         = 3,
        label         = label,
        requesterSrc  = 0,
        requesterName = requester,
        callsign      = dept,
        patrol        = nil,
        coords        = coords,
        accepted      = {},
        createdAt     = now,
        isGunshot     = true,
        alertNum      = alertNum
      }

      calls[id] = call

      for _, dst in ipairs(getPoliceSources()) do
        TriggerClientEvent('pop_police:newBackup', dst, call)
      end

      broadcastCalls()
      mdt('FromF10', call, { source = 'gunshot', code = '10-71', titleKey = 'mdt_call_gunshot' })
    end
  end)
end)

-- ============================
-- EXPORTS & API EXTERNE
-- ============================

-- Crée une alerte F10 (et son appel MDT). extra : voir SPEC §5.3 ; extra.sync = true (dans un thread)
-- attend les insertions et renvoie l'id de l'appel MDT, sinon renvoie true tout de suite.
local function createExternalCall(level, label, coords, requesterName, callsign, extra)
  level = clampLevel(level)
  label = tostring(label or L('f10_ext_label')):sub(1, 64)
  requesterName = tostring(requesterName or L('f10_ext_requester')):sub(1, 64)
  callsign = tostring(callsign or L('f10_ext_callsign')):sub(1, 32)

  coords = sanitizeCoords(coords)
  if not coords then
    print(('^1[pop_police] createCall: invalid coords for "%s".^0'):format(label))
    return false
  end

  local now = os.time()
  globalAlertCounter = globalAlertCounter + 1
  local alertNum = globalAlertCounter

  local query = 'INSERT INTO tab_police_calls (level, label, requesterName, callsign, coords, accepted, createdAt, isGunshot) VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
  local params = { level, label, requesterName, callsign, json.encode(coords), json.encode({}), now, 0 }

  local function done(id)
    if not id or id <= 0 then return nil end
    local call = {
      id            = id,
      level         = level,
      label         = label,
      requesterSrc  = 0, -- 0 = système
      requesterName = requesterName,
      callsign      = callsign,
      patrol        = nil,
      coords        = coords,
      accepted      = {},
      createdAt     = now,
      isGunshot     = false,
      alertNum      = alertNum
    }
    calls[id] = call

    for _, dst in ipairs(getPoliceSources()) do
      TriggerClientEvent('pop_police:newBackup', dst, call)
    end
    broadcastCalls()
    return mdt('FromF10', call, extra or { source = 'alert', code = '10-90', title = label })
  end

  if extra and extra.sync then
    return done(MySQL.insert.await(query, params))
  end
  MySQL.insert(query, params, done)
  return true
end

-- Export serveur : les autres scripts ne peuvent pas passer `extra`.
exports('createCall', function(level, label, coords, requesterName, callsign)
  return createExternalCall(level, label, coords, requesterName, callsign)
end)

-- Event réseau (scripts qui n'ont qu'une logique client)
RegisterNetEvent('pop_police:server:createExternalCall', function(level, label, coords, requesterName, callsign)
  local src = source
  local now = os.time()

  -- Rate-limit de 5 secondes par joueur
  if lastExternalCalls[src] and (now - lastExternalCalls[src]) < 5 then return end
  lastExternalCalls[src] = now

  -- Correctif de sécurité : position recalée sur le ped émetteur au-delà de 50 m (ou si invalide).
  local ped = pedCoords(src)
  if not ped then return end -- NOTE: ped introuvable côté serveur : alerte refusée (option la plus sûre)
  local c = sanitizeCoords(coords)
  if not c or #(vector3(c.x, c.y, c.z) - vector3(ped.x, ped.y, ped.z)) > 50.0 then
    c = ped
  end

  createExternalCall(level, label, c, requesterName, callsign)
end)

-- ============================
-- API POUR LE MDT (table globale)
-- ============================
PopPolice = {
  IsOnDuty = function(src) return onDuty[tonumber(src) or -1] ~= nil end,

  GetDuty = function(src)
    local d = onDuty[tonumber(src) or -1]
    if not d then return nil end
    return {
      name = d.name, grade = d.grade, matricule = d.matricule, callsign = d.callsign, situation = d.situation,
      patrolId = d.patrolId, patrolCallsign = d.patrol and d.patrol.callsign or nil,
      job = d.job, identifier = d.identifier,
    }
  end,

  DutySources = getPoliceSources,
  SetDuty = function(src, state) return setDuty(tonumber(src), state == true) end,
  SetSituation = function(src, code) return setSituation(tonumber(src), code) end,
  CreateExternalCall = createExternalCall,

  MarkAccepted = function(f10Id, src, label)
    local c = calls[f10Id]
    if not c then return false end
    c.accepted[tostring(src)] = tostring(label or L('f10_unit')):sub(1, 32)
    MySQL.query('UPDATE tab_police_calls SET accepted = ? WHERE id = ?', { json.encode(c.accepted), f10Id })
    broadcastCalls()
    return true
  end,

  RemoveCall = removeCall,
}
