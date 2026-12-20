-- MDT (Police app of POP Tab). Grades are framework grade numbers (ESX job_grades.grade, QBCore/Qbox grade.level).
Config.Mdt = {}

-- Minimum grade per right. A number applies to every job of Config.LawJobs; a table sets it per job: { police = 2, sheriff = 1 }.
-- Rights not listed here are open to every officer on duty. Server admins (ACE pop.admin or admin group) have every right.
Config.Mdt.Rights = {
    ['calls.close_any']  = 2, -- close a call you did not take (clôturer l'appel d'un autre)
    ['reports.edit_any'] = 2, -- edit any report, also after the edit window
    ['reports.archive']  = 4, -- archive a published report, see archived reports
    ['evidence.manage']  = 2, -- transfer any evidence, release, destroy, archive
    ['cameras']          = 2, -- city cameras
    ['records.archive']  = 4, -- existing: archive a criminal record line (was grade "boss")
    ['bulletin.manage']  = 4, -- existing: remove someone else's announcement (was grade "boss")
}

-- Radio status buttons (code shown as is, label from locales).
Config.Mdt.Status = {
    { code = '10-8',  key = 'mdt_status_available' },
    { code = '10-76', key = 'mdt_status_enroute' },
    { code = '10-23', key = 'mdt_status_onscene' },
    { code = '10-6',  key = 'mdt_status_busy' },
    { code = '10-7',  key = 'mdt_status_break' },
}

Config.Mdt.Calls = {
    ExpireMinutes = 30, -- unanswered call closes itself
    HistoryDays = 30,
    MaxTakers = 4,
    -- Calls an officer can create from the tablet (label: locale mdt_calltype_<id>). level: 1 low, 2 normal, 3 urgent.
    Types = {
        { id = 'traffic',  code = '10-38', level = 1 },
        { id = 'suspect',  code = '10-37', level = 2 },
        { id = 'accident', code = '10-50', level = 2 },
        { id = 'pursuit',  code = '10-80', level = 3 },
        { id = 'backup',   code = '10-78', level = 3 },
    },
}

Config.Mdt.Emergency = { command = '911', cooldown = 60, level = 2 }

Config.Mdt.Reports = {
    Types = { 'arrest', 'incident', 'accident', 'investigation', 'seizure', 'complaint', 'other' }, -- label: mdt_rtype_<type>
    EditHours = 24,
    MaxLinks = 30,
    BodyMax = 3500, -- report text length (POP Tab refuses calls over 4 KB, so keep it under ~3500)
}

Config.Mdt.Evidence = {
    AllowedDomains = { 'r2.fivemanage.com', 'i.imgur.com' }, -- photo links accepted (subdomains included)
    MaxImages = 5,
}

-- City cameras. label/group are place names (kept here so servers can rename them). Adjust with /mdtcam (Config.Debug).
Config.Mdt.CameraMaxTurn = 45
Config.Mdt.Cameras = {
    { id = 'fleeca_legion', group = 'Banques',  label = 'Fleeca Legion',      coords = vec3(150.6, -1038.6, 31.4),  rot = vec3(-25.0, 0.0, 135.0), fov = 60.0 },
    { id = 'fleeca_r68',    group = 'Banques',  label = 'Fleeca Route 68',    coords = vec3(1178.9, 2705.0, 40.1),  rot = vec3(-25.0, 0.0, 320.0), fov = 60.0 },
    { id = 'pacific',       group = 'Banques',  label = 'Pacific Standard',   coords = vec3(239.0, 216.0, 109.5),   rot = vec3(-20.0, 0.0, 60.0),  fov = 70.0 },
    { id = 'vangelico',     group = 'Commerces', label = 'Vangelico',         coords = vec3(-627.0, -239.5, 40.4),  rot = vec3(-25.0, 0.0, 300.0), fov = 70.0 },
    { id = 'ltd_strawberry', group = 'Commerces', label = '24/7 Strawberry',  coords = vec3(29.5, -1340.5, 31.4),   rot = vec3(-25.0, 0.0, 135.0), fov = 70.0 },
    { id = 'mrpd_front',    group = 'Ville',    label = 'Mission Row PD',     coords = vec3(412.0, -995.0, 35.0),   rot = vec3(-15.0, 0.0, 300.0), fov = 60.0 },
    { id = 'legion_square', group = 'Ville',    label = 'Legion Square',      coords = vec3(220.0, -900.0, 45.0),   rot = vec3(-20.0, 0.0, 150.0), fov = 60.0 },
}
