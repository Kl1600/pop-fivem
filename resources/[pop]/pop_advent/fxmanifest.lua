fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_advent'
author 'KL'
description 'Christmas advent calendar: a clerk at the market, one box to open per day (Unbbound first, any framework, 5 languages)'
version '1.0.0'

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/*.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/*.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/**',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}
