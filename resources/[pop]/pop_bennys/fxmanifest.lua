fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_bennys'
author 'KL'
description "Benny's Motor Works: vehicle customization paid with items (5 languages, any framework)"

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
    'client/camera.lua',
    'client/menu.lua',
    'client/preview.lua',
    'client/zone.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/payment.lua',
    'server/admin.lua',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '1.0.0'
