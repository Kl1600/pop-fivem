fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_bikerental'
author 'KL'
description 'Bike rental paid in cash (5 languages, any framework)'

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/main.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/common.lua',
    'server/main.lua',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '1.0.0'
