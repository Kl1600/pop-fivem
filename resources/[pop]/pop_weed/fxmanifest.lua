fx_version 'cerulean'
game 'gta5'
lua54 'yes'
use_experimental_fxv2_oal 'yes'

name 'pop_weed'
author 'KL'
version '1.0.0'
description 'Cannabis growing: plant, water, grow and harvest (any framework)'

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/plants.lua',
    'client/placement.lua',
    'client/hud.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/common.lua',
    'server/main.lua',
    'server/actions.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/kit/pop.css',
    'html/kit/pop.js',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}
