fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_hud'
author 'KL'
description 'HUD: round minimap, health, hunger, thirst, voice, clock'

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/status.lua',
    'client/framework.lua',
    'client/minimap.lua',
}

ui_page 'html/index.html'

files {
    'html/glass.css',
    'html/script.js',
    'html/styles.css',
    'html/index.html',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '1.0.0'
