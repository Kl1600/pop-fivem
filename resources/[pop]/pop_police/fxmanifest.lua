fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'KL'
description 'POP Police Dispatch'
version '1.0.0'

dependencies {
  'es_extended',
  'oxmysql'
}

shared_scripts {
  'config.lua',
  'actions/config.lua',
}

client_scripts {
  '@es_extended/imports.lua',
  'client.lua',
  'actions/client.lua',
}

server_scripts {
  '@oxmysql/lib/MySQL.lua',
  'server.lua',
  'actions/server.lua',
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
}

-- Exports pour les autres scripts
export 'createCall'
server_export 'createCall'