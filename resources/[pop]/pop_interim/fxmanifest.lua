fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_interim'
author 'KL'
description "Agence d'intérim : menu NUI (style pop_emotes) au blip Intérim"
version '1.0.0'

-- Aucune dépendance obligatoire : framework (ESX, QBCore, Qbox, standalone) détecté dans bridge/.

ui_page 'html/index.html'

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client.lua',
}

server_scripts {
    'bridge/server.lua',
    'server.lua',
}

files {
    'html/glass.css',
    'html/index.html',
    'html/css/style.css',
    'html/js/app.js',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}
