fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_vehicleshop'
author 'KL'
description 'POP vehicle shop: catalogue, test drive, purchase'

dependency 'oxmysql'

shared_scripts { 'config.lua', 'shared/*.lua', 'locales/*.lua' }

client_scripts {
    'bridge/client.lua',
    'client/main.lua',
    'client/preview.lua',
    'client/testdrive.lua',
    'client/nui.lua',
    'client/immersion.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'bridge/server.lua',
    'server/main.lua',
    'server/plates.lua',
    'server/owned.lua',
    'server/keys.lua',
    'server/purchase.lua',
}

ui_page 'html/index.html'
files {
    'html/glass.css', 'html/index.html', 'html/style.css', 'html/script.js', 'html/i18n.js' }

escrow_ignore { 'config.lua', 'locales/*.lua', 'bridge/*.lua' }

version '1.0.0'
