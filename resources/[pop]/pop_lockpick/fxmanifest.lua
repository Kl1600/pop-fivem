fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pop_lockpick'
author 'KL'
description 'POP Lockpick: vehicle lockpicking, hotwiring and pop_doorlock doors, server-validated (pop_skillcheck mini-game)'

-- No hard dependency: pop_skillcheck, pop_doorlock and pop_police are used when started.
-- (Aucune dépendance obligatoire : pop_skillcheck, pop_doorlock et pop_police sont utilisés s'ils tournent.)

shared_scripts {
    'config.lua',
    'shared/*.lua',
    'locales/*.lua',
}

client_scripts {
    'bridge/client.lua',
    'client/main.lua',
    'client/vehicle.lua',
    'client/doors.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/main.lua',
}

-- Kit only (progress bar and prompt HUD). (Kit seul : barre de progression et prompt.)
ui_page 'web/index.html'

files {
    'web/index.html',
    'web/kit/*',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'bridge/*.lua',
}

version '1.0.0'
