fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_fuel'
author 'KL'
description 'Fuel: consumption and gas stations (cash or card)'

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/consumption.lua',
    'client/stations.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/glass.css',
    'html/index.html',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '1.0.0'
