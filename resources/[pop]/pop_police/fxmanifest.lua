fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'KL'
description 'POP Police Dispatch'
version '1.0.0'

-- Seule dépendance : oxmysql. Framework (ESX, QBCore, Qbox ou aucun) détecté par bridge/.
dependencies {
  'oxmysql'
}

shared_scripts {
  'config.lua',
  'actions/config.lua',
  'mdt/config.lua',
  'shared/locale.lua',
  'shared/callback.lua',
  'locales/*.lua',
}

client_scripts {
  'bridge/client.lua',
  'client.lua',
  'actions/client.lua',
  'mdt/client.lua',
}

server_scripts {
  '@oxmysql/lib/MySQL.lua',
  'bridge/server.lua',
  'bridge/db.lua',
  'server.lua',
  'actions/server.lua',
  'mdt/core.lua',
  'mdt/calls.lua',
  'mdt/reports.lua',
  'mdt/evidence.lua',
  'mdt/cameras.lua',
  'actions/tablet.lua',
}

ui_page 'html/index.html'

files {
  'html/glass.css',
  'html/index.html',
  'html/styles.css',
  'html/script.js',
  'html/actions.css',
  'html/actions.js',
  'html/mdt/index.html',
  'html/mdt/mdt.js',
  'html/mdt/mdt.css',
}

-- Fichiers laissés ouverts en cas de vente (escrow).
escrow_ignore {
  'config.lua',
  'actions/config.lua',
  'mdt/config.lua',
  'locales/*.lua',
  'bridge/*.lua',
}

-- Exports serveur pour les autres scripts : createCall (F10), SetCameraOnline (caméras du MDT).
server_export 'createCall'
server_export 'SetCameraOnline'
