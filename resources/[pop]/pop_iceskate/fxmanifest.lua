fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_iceskate'
author 'KL'
description 'Ice skating rink: skate rental and glide physics (Unbbound first, any framework, 5 languages)'

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/compat.lua',
    'client/skate.lua',
    'client/main.lua',
    'client/skates.lua',
    'client/tp_temp.lua', -- TEMPORAIRE
}

server_scripts {
    'bridge/server.lua',
    'server/compat.lua',
    'server/main.lua',
    'server/tp_temp.lua', -- TEMPORAIRE
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

files {
    'stream/pop_iceskate.ytyp',
}

data_file 'DLC_ITYP_REQUEST' 'stream/pop_iceskate.ytyp'

version '1.0.0'
