fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_enterprisegarage'
author 'KL'
description 'Company garage: persistent fleet per job (works with pop_vehiclepersistence if running)'

dependency 'oxmysql'

ui_page 'html/index.html'

files {
    'html/glass.css',
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/vehicle.lua',
    'client/main.lua',
    'client/zones.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'bridge/server.lua',
    'server/common.lua',
    'server/fleet.lua',
    'server/garage.lua',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '1.0.0'
