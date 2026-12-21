fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_flycar'
author 'KL'
description 'Staff: make your own vehicle fly (third-eye / alt-click option, or /vol). Unbbound first, any framework, 5 languages'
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

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}
